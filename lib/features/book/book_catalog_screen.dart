import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/conference_page_header.dart';
import '../../app/kp_remote_config.dart';
import '../../l10n/generated/app_localizations.dart';
import 'book_catalog.dart';
import 'book_catalog_cache.dart';
import 'archive_pdf_screen.dart';
import 'archive_pdf_download.dart';
import 'book_download_policy.dart';
import 'book_cover_cache.dart';
import 'book_pdf_export.dart';

const bookCatalogAsset = 'assets/book_catalog.json';

BookCatalogRepository _configuredRepository() {
  const rawUrl = String.fromEnvironment('KP_BOOK_CATALOG_URL');
  final endpoint = Uri.tryParse(rawUrl);
  return BookCatalogRepository(
    loadBundled: () => rootBundle.loadString(bookCatalogAsset),
    endpoint: endpoint,
    cache: createBookCatalogCache(
      sha256
          .convert(utf8.encode('archive-v1:$rawUrl'))
          .toString()
          .substring(0, 20),
    ),
    loadRemoteConfig: Firebase.apps.isEmpty
        ? null
        : () => loadKpRemoteConfig('kp_book_catalog'),
  );
}

class BookCatalogScreen extends StatefulWidget {
  const BookCatalogScreen({
    super.key,
    this.repository,
    this.downloads,
    this.viewPreference,
    this.covers,
    this.active = true,
    this.embedded = false,
    this.legacyEdition,
    this.refreshLegacyEdition,
    this.legacyEditionBusy = false,
    this.openSource,
    this.savePdfToDevice,
    this.allowMobileDownloads = false,
    this.checkDownloadConnection = checkBookDownloadConnection,
  });

  final BookCatalogRepository? repository;
  final ArchivePdfDownloads? downloads;
  final BookCatalogCache? viewPreference;
  final BookCoverCache? covers;
  final bool active;
  final bool embedded;
  final Widget? legacyEdition;
  final Future<void> Function()? refreshLegacyEdition;
  final bool legacyEditionBusy;
  final Future<bool> Function(Uri)? openSource;
  final Future<bool> Function(String filename, Uint8List pdf)? savePdfToDevice;
  final bool allowMobileDownloads;
  final Future<BookDownloadConnection> Function() checkDownloadConnection;

  @override
  State<BookCatalogScreen> createState() => _BookCatalogScreenState();
}

class _BookCatalogScreenState extends State<BookCatalogScreen> {
  late final _repository = widget.repository ?? _configuredRepository();
  late final _downloads = widget.downloads ?? ArchivePdfDownloads();
  final _saved = <String, SavedArchivePdf>{};
  final _transfers = <String, _BookTransfer>{};
  final _failed = <String, _BookDownloadError>{};
  final _opening = <String>{};
  bool _exporting = false;
  final _exportStatus = <String, bool>{};

  bool get _canExport => widget.savePdfToDevice != null || canExportBookPdf;
  BookCatalog? _catalog;
  bool _loading = true;
  bool _refreshFailed = false;
  bool _refreshing = false;

  late final _layoutCache =
      widget.viewPreference ?? createBookCatalogCache('view-mode');
  Future<void> _viewWrites = Future.value();
  bool _listView = false;
  bool _changedView = false;
  final _bookState = ValueNotifier<int>(0);

  Future<void> _restoreView() async {
    try {
      final preferList = await _layoutCache.read() == 'true';
      if (mounted && !_changedView && preferList == true) {
        setState(() => _listView = true);
      }
    } catch (_) {
      // The cover view is the default when preferences are unavailable.
    }
  }

  Future<void> _toggleView() async {
    _changedView = true;
    setState(() => _listView = !_listView);
    final value = _listView.toString();
    _viewWrites = _viewWrites.then((_) async {
      try {
        await _layoutCache.write(value);
      } catch (_) {
        // Switching still works for this session.
      }
    });
    await _viewWrites;
  }

  void _updateBookState(VoidCallback change) {
    setState(change);
    _bookState.value++;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_restoreView());
    unawaited(_load());
    unawaited(_refreshSaved());
  }

  Future<void> _load() async {
    BookCatalog? catalog;
    try {
      catalog = await _repository.initial();
    } catch (_) {
      // Render a recoverable empty state below.
    }
    if (!mounted) return;
    setState(() {
      _catalog = catalog;
      _loading = false;
    });
    if (_repository.canRefresh) await _refresh();
  }

  Future<void> _refreshBooks() async {
    await Future.wait([
      if (_repository.canRefresh) _refresh(),
      if (widget.refreshLegacyEdition case final refresh?) refresh(),
    ]);
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _refreshFailed = false;
    });
    try {
      final catalog = await _repository.refresh(_catalog);
      if (mounted) setState(() => _catalog = catalog);
    } catch (_) {
      if (mounted) setState(() => _refreshFailed = true);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _openSource(Uri source) async {
    try {
      final opened =
          await (widget.openSource?.call(source) ??
              launchUrl(source, mode: LaunchMode.externalApplication));
      if (opened || !mounted) return;
    } catch (_) {
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.guideOpenLinkFailed),
      ),
    );
  }

  Future<void> _refreshSaved() async {
    try {
      final files = await _downloads.downloads();
      if (!mounted) return;
      setState(() {
        _saved.clear();
        for (final file in files) {
          _saved[file.id] = file;
        }
      });
    } catch (_) {
      // The archive remains browseable if local storage is unavailable.
    }
  }

  @override
  void dispose() {
    for (final transfer in _transfers.values) {
      transfer.cancel();
    }
    _bookState.dispose();
    super.dispose();
  }

  Future<void> _saveToDevice(BookCatalogEntry book, Uint8List pdf) async {
    final title = book.title
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_')
        .trim();
    final filename =
        '${book.year} - ${String.fromCharCodes(title.runes.take(80))}.pdf';
    final saved = await (widget.savePdfToDevice ?? exportBookPdf)(
      filename,
      pdf,
    );
    if (mounted && saved) _updateBookState(() => _exportStatus[book.id] = true);
  }

  Future<void> _exportSaved(BookCatalogEntry book) async {
    if (_exporting) return;
    _updateBookState(() {
      _exporting = true;
      _exportStatus.remove(book.id);
    });
    try {
      final pdf = await _downloads.read(book.id);
      if (!mounted) return;
      if (pdf == null) {
        _updateBookState(() {
          _saved.remove(book.id);
          _exportStatus[book.id] = false;
        });
      } else {
        await _saveToDevice(book, pdf);
      }
    } catch (_) {
      if (mounted) _updateBookState(() => _exportStatus[book.id] = false);
    } finally {
      if (mounted) _updateBookState(() => _exporting = false);
    }
  }

  Future<void> _download(BookCatalogEntry book, {bool toDevice = false}) async {
    if (_transfers.containsKey(book.id) || (toDevice && _exporting)) return;
    final transfer = _BookTransfer();
    _updateBookState(() {
      _failed.remove(book.id);
      _exportStatus.remove(book.id);
      if (toDevice) _exporting = true;
      _transfers[book.id] = transfer;
    });
    try {
      final connection = await widget.checkDownloadConnection();
      if (!mounted || transfer.cancelled) return;
      final decision = bookDownloadDecision(
        connection,
        allowMobileDownloads: widget.allowMobileDownloads,
        manual: true,
      );
      if (decision == BookDownloadDecision.offline) {
        _updateBookState(() => _failed[book.id] = _BookDownloadError.offline);
        return;
      }
      if (decision == BookDownloadDecision.defer) return;
      if (decision == BookDownloadDecision.confirm &&
          (!await confirmArchiveMobileDownload(context) ||
              !mounted ||
              transfer.cancelled)) {
        return;
      }
      _updateBookState(() => transfer.started = true);
      final pdf = await _downloads.download(
        book,
        keepInApp: !toDevice,
        abortTrigger: transfer.abort.future,
        onProgress: (received, total) {
          if (!mounted ||
              transfer.cancelled ||
              _transfers[book.id] != transfer) {
            return;
          }
          final progress = total == null || total <= 0
              ? null
              : (received / total).clamp(0.0, 1.0);
          final percent = progress == null ? null : (progress * 100).floor();
          if (percent != transfer.percent) {
            _updateBookState(() => transfer.percent = percent);
          }
        },
        onSaving: () {
          if (mounted) _updateBookState(() => transfer.saving = true);
        },
      );
      if (mounted && toDevice) {
        try {
          await _saveToDevice(book, pdf);
        } catch (_) {
          if (mounted) _updateBookState(() => _exportStatus[book.id] = false);
        }
      } else if (mounted) {
        _updateBookState(
          () => _saved[book.id] = (
            id: book.id,
            title: book.title,
            bytes: pdf.length,
          ),
        );
      }
    } catch (_) {
      if (mounted && !transfer.cancelled) {
        _updateBookState(() => _failed[book.id] = _BookDownloadError.failed);
      }
    } finally {
      if (mounted) {
        _updateBookState(() {
          _transfers.remove(book.id);
          if (toDevice) _exporting = false;
        });
      }
    }
  }

  Future<void> _read(BookCatalogEntry book) async {
    if (_opening.contains(book.id)) return;
    setState(() => _opening.add(book.id));
    try {
      final path = await _downloads.localPath(book.id);
      final pdf = path == null ? await _downloads.read(book.id) : null;
      if (!mounted) return;
      if (pdf != null || path != null) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => path != null
                ? ArchivePdfReader.file(book: book, path: path)
                : ArchivePdfReader(book: book, pdf: pdf!),
          ),
        );
        return;
      }
    } catch (_) {
      // Reoffer download if a cached file is missing or unreadable.
    } finally {
      if (mounted) setState(() => _opening.remove(book.id));
    }
    if (mounted) setState(() => _saved.remove(book.id));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final books = _catalog?.entries ?? const <BookCatalogEntry>[];

    final columns =
        MediaQuery.sizeOf(context).width < 340 &&
            MediaQuery.textScalerOf(context).scale(14) > 22
        ? 1
        : 2;
    List<Widget> actions({ButtonStyle? style}) => [
      IconButton(
        style: style,
        tooltip: _listView ? s.bookShowCoverView : s.bookShowListView,
        onPressed: _toggleView,
        icon: Icon(
          _listView ? Icons.grid_view_outlined : Icons.view_list_outlined,
        ),
      ),
      if (_repository.canRefresh || widget.refreshLegacyEdition != null)
        IconButton(
          style: style,
          tooltip: s.bookArchiveRefresh,
          onPressed: _loading || _refreshing || widget.legacyEditionBusy
              ? null
              : _refreshBooks,
          icon: const Icon(Icons.refresh),
        ),
    ];

    final list = CustomScrollView(
      key: const PageStorageKey('book-pdf-archive'),
      slivers: [
        if (widget.embedded)
          SliverToBoxAdapter(
            child: ConferencePageHeader(
              title: s.bookTitle,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: actions(
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white54,
                  ),
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              if (_loading || _refreshing) ...[
                const SizedBox(height: 8),
                Text(s.bookOpening, style: theme.textTheme.bodySmall),
              ],
              if (_refreshFailed) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    s.bookArchiveRefreshFailed,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              if (!_loading && books.isEmpty) ...[
                const SizedBox(height: 12),
                Text(s.bookArchiveEmpty),
              ],

              if (widget.legacyEdition case final legacy?) ...[
                const SizedBox(height: 8),
                legacy,
              ],
              if (books.isNotEmpty) const SizedBox(height: 8),
              if (_listView)
                for (final book in books) ...[
                  _listRow(book),
                  if (book != books.last)
                    const Divider(height: 1, indent: 8, endIndent: 8),
                ]
              else
                for (var index = 0; index < books.length; index += columns)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _shelfCell(books[index])),
                        if (columns == 2) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: index + 1 < books.length
                                ? _shelfCell(books[index + 1])
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
            ]),
          ),
        ),
      ],
    );
    return widget.embedded
        ? list
        : Scaffold(
            appBar: AppBar(title: Text(s.bookArchiveTitle), actions: actions()),
            body: list,
          );
  }

  String _status(AppLocalizations s, BookCatalogEntry book) {
    if (_saved.containsKey(book.id)) return s.bookPdfSaved;
    if (_transfers.containsKey(book.id)) return s.bookPdfDownloading;
    if (book.pdf != null) return s.bookPdfNotDownloaded;
    return switch (book.availability) {
      BookCatalogAvailability.source => s.bookArchiveSource,
      BookCatalogAvailability.unavailable => s.bookArchiveUnavailable,
      BookCatalogAvailability.forthcoming => s.bookUnpublished,
    };
  }

  void _activate(BookCatalogEntry book) {
    _exportStatus.remove(book.id);
    unawaited(_showBook(book));
  }

  Widget _checkmark({required String id}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: ValueKey('book-downloaded-$id'),
      width: 25,
      height: 25,
      decoration: BoxDecoration(
        color: dark ? const Color(0xffa5e8bd) : const Color(0xff10603a),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.check,
        color: dark ? const Color(0xff07341d) : Colors.white,
        size: 17,
      ),
    );
  }

  Widget _cover(BookCatalogEntry book) {
    final palette = Theme.of(context).colorScheme;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.primaryContainer, palette.surfaceContainerHighest],
        ),
        border: BorderDirectional(
          start: BorderSide(
            color: palette.primary.withValues(alpha: .44),
            width: 4,
          ),
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          PositionedDirectional(
            top: -18,
            end: -28,
            child: Container(
              width: 105,
              height: 105,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: palette.primary.withValues(alpha: .22),
                ),
              ),
            ),
          ),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.menu_book_outlined,
                      size: 29,
                      color: palette.onPrimaryContainer,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${book.year}',
                      style: TextStyle(
                        color: palette.onPrimaryContainer,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final url = book.coverUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: url == null || !widget.active
            ? fallback
            : ColoredBox(
                color: palette.surfaceContainerHighest,
                child: _CoverPreview(
                  key: ValueKey((
                    url,
                    widget.allowMobileDownloads,
                    widget.covers,
                  )),
                  url: url,
                  cache: widget.covers ?? bookCoverCache,
                  checkConnection: widget.checkDownloadConnection,
                  allowMobileDownloads: widget.allowMobileDownloads,
                  fallback: fallback,
                ),
              ),
      ),
    );
  }

  String _catalogCaption(AppLocalizations s, BookCatalogEntry book) {
    final forthcoming =
        book.availability == BookCatalogAvailability.forthcoming &&
        book.pdf == null &&
        !_saved.containsKey(book.id);
    return forthcoming ? '${book.year} · ${s.bookUnpublished}' : '${book.year}';
  }

  Widget _shelfCell(BookCatalogEntry book) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final saved = _saved.containsKey(book.id);
    final transfer = _transfers[book.id];
    final error = _failed[book.id];
    return Semantics(
      key: ValueKey('catalog-book-${book.id}'),
      button: true,
      label: '${book.title}, ${book.year}. ${_status(s, book)}',
      onTap: () => _activate(book),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => _activate(book),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  _cover(book),
                  if (saved)
                    PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: _checkmark(id: book.id),
                    )
                  else if (error != null)
                    PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: Icon(
                        Icons.error_outline,
                        color: theme.colorScheme.error,
                      ),
                    ),
                  if (transfer?.started == true)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: transfer?.percent == null
                            ? null
                            : transfer!.percent! / 100,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(book.title, style: theme.textTheme.titleSmall),
              Text(
                _catalogCaption(s, book),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _listRow(BookCatalogEntry book) {
    final s = AppLocalizations.of(context)!;
    final saved = _saved.containsKey(book.id);
    return Semantics(
      key: ValueKey('catalog-book-${book.id}'),
      button: true,
      label: '${book.title}, ${book.year}. ${_status(s, book)}',
      onTap: () => _activate(book),
      excludeSemantics: true,
      child: ListTile(
        dense: true,
        minTileHeight: 52,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        title: Text(book.title),
        subtitle: Text(_catalogCaption(s, book)),
        trailing: saved
            ? _checkmark(id: book.id)
            : _transfers.containsKey(book.id)
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                _failed.containsKey(book.id)
                    ? Icons.error_outline
                    : Icons.chevron_right,
              ),
        onTap: () => _activate(book),
      ),
    );
  }

  Future<void> _showBook(BookCatalogEntry book) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: ValueListenableBuilder<int>(
          valueListenable: _bookState,
          builder: (context, value, child) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [_bookDetails(context, book)],
          ),
        ),
      ),
    ),
  );

  Widget _bookDetails(BuildContext context, BookCatalogEntry book) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final saved = _saved[book.id];
    final transfer = _transfers[book.id];
    final error = _failed[book.id];
    final source = book.source;
    final status = switch ((saved, book.pdf, book.availability)) {
      (final SavedArchivePdf _, _, _) => s.bookPdfSaved,
      (_, final Uri _, _) => s.bookPdfNotDownloaded,
      (_, _, BookCatalogAvailability.source) => s.bookArchiveSource,
      (_, _, BookCatalogAvailability.unavailable) => s.bookArchiveUnavailable,
      (_, _, BookCatalogAvailability.forthcoming) => s.bookUnpublished,
    };

    final unavailable = saved == null && book.pdf == null;

    Widget? action;
    if (transfer == null && !unavailable) {
      final label = saved != null
          ? s.bookPdfOpenBook
          : error != null
          ? s.retry
          : s.bookGetBook;
      action = FilledButton.icon(
        key: ValueKey('book-pdf-action-${book.id}'),
        onPressed: saved == null
            ? () => _download(book)
            : () {
                Navigator.pop(context);
                unawaited(_read(book));
              },
        icon: Icon(
          saved != null
              ? Icons.menu_book_outlined
              : error != null
              ? Icons.refresh
              : Icons.download_outlined,
        ),
        label: Text(label),
      );
    } else if (transfer == null && source != null) {
      action = OutlinedButton.icon(
        onPressed: () => _openSource(source),
        icon: const Icon(Icons.open_in_new),
        label: Text(s.bookPdfSourceWebsite),
      );
    }

    final metadata = Text(
      [
        '${book.year}',
        if (!unavailable) 'PDF',
        if (transfer == null && error == null) status,
      ].join(' \u00b7 '),
      style: theme.textTheme.labelMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    );
    final contents = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: 68, child: _cover(book)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(book.title, style: theme.textTheme.titleSmall),
                  metadata,
                ],
              ),
            ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonLabel,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        if (action != null) ...[const SizedBox(height: 12), action],
        if (_canExport && transfer == null && !unavailable) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _exporting
                ? null
                : saved != null
                ? () => _exportSaved(book)
                : () => _download(book, toDevice: true),
            icon: const Icon(Icons.save_alt_outlined),
            label: Text(
              saved != null ? s.bookPdfSaveToPhone : s.bookPdfDownloadToPhone,
            ),
          ),
        ],
        if (_exportStatus[book.id] case final bool exported)
          Semantics(
            liveRegion: true,
            child: Text(exported ? s.bookPdfExported : s.bookPdfExportFailed),
          ),
        if (transfer != null && transfer.started) ...[
          const SizedBox(height: 5),
          LinearProgressIndicator(
            value: transfer.percent == null ? null : transfer.percent! / 100,
            semanticsLabel: s.bookPdfDownloading,
          ),
          const SizedBox(height: 4),
          Text(
            transfer.percent == null
                ? s.bookPdfDownloading
                : '${s.bookPdfDownloading} (${transfer.percent}%)',
          ),
          if (transfer.started && !transfer.saving && !transfer.cancelled)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => _updateBookState(transfer.cancel),
                style: TextButton.styleFrom(minimumSize: const Size.square(48)),
                child: Text(
                  MaterialLocalizations.of(context).cancelButtonLabel,
                ),
              ),
            ),
        ],
        if (error != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              error == _BookDownloadError.offline
                  ? s.bookDownloadNoConnection
                  : s.bookUpdateFailed,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ),
          if (error == _BookDownloadError.failed && source != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => _openSource(source),
                style: TextButton.styleFrom(minimumSize: const Size.square(48)),
                icon: const Icon(Icons.open_in_new),
                label: Text(s.bookPdfSourceWebsite),
              ),
            ),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: contents,
      ),
    );
  }
}

class _CoverPreview extends StatefulWidget {
  const _CoverPreview({
    super.key,
    required this.url,
    required this.cache,
    required this.checkConnection,
    required this.allowMobileDownloads,
    required this.fallback,
  });

  final Uri url;
  final BookCoverCache cache;
  final Future<BookDownloadConnection> Function() checkConnection;
  final bool allowMobileDownloads;
  final Widget fallback;

  @override
  State<_CoverPreview> createState() => _CoverPreviewState();
}

class _CoverPreviewState extends State<_CoverPreview> {
  late final _bytes = widget.cache.read(
    widget.url,
    allowMobileDownloads: widget.allowMobileDownloads,
    checkConnection: widget.checkConnection,
  );

  Widget _loading(BuildContext context) => _CoverSkeleton(
    key: const ValueKey('book-cover-loading'),
    label: AppLocalizations.of(context)!.bookCoverLoading,
  );

  @override
  Widget build(BuildContext context) {
    Widget frame(BuildContext context, Widget child, int? frame, bool sync) =>
        sync || frame != null ? child : _loading(context);
    if (kIsWeb) {
      return Image.network(
        widget.url.toString(),
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        cacheWidth: 480,
        frameBuilder: frame,
        errorBuilder: (_, _, _) => widget.fallback,
      );
    }
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _loading(context);
        }
        final bytes = snapshot.data;
        if (bytes == null) return widget.fallback;
        return Image.memory(
          bytes,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          cacheWidth: 480,
          frameBuilder: frame,
          errorBuilder: (_, _, _) => widget.fallback,
        );
      },
    );
  }
}

class _CoverSkeleton extends StatefulWidget {
  const _CoverSkeleton({super.key, required this.label});

  final String label;

  @override
  State<_CoverSkeleton> createState() => _CoverSkeletonState();
}

class _CoverSkeletonState extends State<_CoverSkeleton>
    with SingleTickerProviderStateMixin {
  late final _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  bool _animate = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (animate == _animate) return;
    _animate = animate;
    if (_animate) {
      _shimmer.repeat();
    } else {
      _shimmer.stop();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF303030) : const Color(0xFFE2E2E2);
    final highlight = dark ? const Color(0xFF414141) : const Color(0xFFF2F2F2);
    return Semantics(
      label: widget.label,
      child: _animate
          ? RepaintBoundary(
              child: AnimatedBuilder(
                animation: _shimmer,
                builder: (context, child) {
                  final position = -1.8 + 3.6 * _shimmer.value;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(position - .75, 0),
                        end: Alignment(position + .75, 0),
                        colors: [base, highlight, base],
                        stops: const [0, .5, 1],
                      ),
                    ),
                    child: child,
                  );
                },
                child: const SizedBox.expand(),
              ),
            )
          : ColoredBox(color: base, child: const SizedBox.expand()),
    );
  }
}

enum _BookDownloadError { offline, failed }

class _BookTransfer {
  final abort = Completer<void>();
  int? percent;
  bool started = false;
  bool saving = false;
  bool get cancelled => abort.isCompleted;

  void cancel() {
    if (!saving && !cancelled) abort.complete();
  }
}
