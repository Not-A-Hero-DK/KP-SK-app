import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/conference_page_header.dart';
import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import 'book_download_policy.dart';
import 'book_reading_store.dart';
import 'book_updates.dart';
import 'epub_book.dart';

class BookScreen extends StatefulWidget {
  const BookScreen({
    super.key,
    this.preview,
    this.readingStore,
    this.updates,
    this.allowMobileDownloads = false,
    this.checkDownloadConnection = checkBookDownloadConnection,
  });

  static const previewEnabled = bool.fromEnvironment(
    'KP_BOOK_PREVIEW',
    defaultValue: kDebugMode,
  );

  /// Tests can exercise both the unpublished and preview branches.
  final bool? preview;
  final BookReadingStore? readingStore;
  final BookUpdates? updates;
  final bool allowMobileDownloads;
  final Future<BookDownloadConnection> Function() checkDownloadConnection;

  static BookUpdates? configuredPreviewUpdates({bool? preview}) {
    const manifestUrl = String.fromEnvironment('KP_BOOK_MANIFEST_URL');
    return (preview ?? previewEnabled) && manifestUrl.isNotEmpty
        ? BookUpdates(Uri.tryParse(manifestUrl))
        : null;
  }

  @override
  State<BookScreen> createState() => _BookScreenState();
}

enum _BookStatus { current, checkFailed, updated, updateFailed, offline }

class _BookScreenState extends State<BookScreen> {
  final _reading = _ReadingState();
  late final BookReadingStore _readingStore;
  Future<void>? _readingWrites;
  late final BookUpdates? _updates;
  Future<BookEdition>? _book;
  BookRevision? _available;
  _BookStatus? _message;
  bool _busy = false;

  bool get _preview => widget.preview ?? BookScreen.previewEnabled;

  @override
  void initState() {
    super.initState();
    _readingStore = widget.readingStore ?? createBookReadingStore();
    _updates =
        widget.updates ??
        BookScreen.configuredPreviewUpdates(preview: _preview);
    if (_preview) _book = _load();
  }

  Future<BookEdition> _load() async {
    final edition = await _loadEdition();
    try {
      final stored = await _readingStore.read();
      if (mounted && stored != null) _reading.restore(stored, edition);
    } catch (_) {
      // A missing or unreadable local preference does not block the EPUB.
    }
    return edition;
  }

  Future<BookEdition> _loadEdition() async {
    final updated = await _updates?.loadOffline();
    if (updated != null) return updated;
    final bytes = await rootBundle.load('assets/book/preview.epub');
    final content = bytes.buffer.asUint8List(
      bytes.offsetInBytes,
      bytes.lengthInBytes,
    );
    final book = await compute(EpubBook.read, content);
    return BookEdition(1, content.lengthInBytes, book);
  }

  Future<void> _check(BookEdition edition) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final revision = await _updates!.check(edition.revision);
      if (!mounted) return;
      setState(() {
        _available = revision;
        if (revision == null) _message = _BookStatus.current;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = _BookStatus.checkFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download(BookRevision revision) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final connection = await widget.checkDownloadConnection();
      if (!mounted) return;
      final decision = bookDownloadDecision(
        connection,
        allowMobileDownloads: widget.allowMobileDownloads,
        manual: true,
      );
      switch (decision) {
        case BookDownloadDecision.offline:
          setState(() => _message = _BookStatus.offline);
          return;
        case BookDownloadDecision.defer:
          return;
        case BookDownloadDecision.confirm:
          if (!await _confirmDownloadOnce() || !mounted) return;
        case BookDownloadDecision.allow:
          break;
      }
      final edition = await _updates!.download(revision);
      if (!mounted) return;
      setState(() {
        _available = null;
        _book = Future.value(edition);
        // Section order can change between editions.
        _reading.resetPosition();
        _message = _BookStatus.updated;
      });
      _saveReading(edition);
    } catch (_) {
      if (mounted) {
        setState(() => _message = _BookStatus.updateFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmDownloadOnce() async {
    final s = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: Text(s.bookDownloadMobileTitle),
            content: Text(s.bookDownloadMobileMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(material.cancelButtonLabel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(s.bookDownloadOnce),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _saveReading(BookEdition edition) {
    final snapshot = _reading.snapshot(edition.revision);
    Future<void> write() async {
      try {
        await _readingStore.write(snapshot);
      } catch (_) {
        // Keep the session usable when device storage is unavailable.
      }
    }

    final pending = _readingWrites;
    _readingWrites = pending == null ? write() : pending.then((_) => write());
  }

  Future<void> _open(BookEdition edition, {required bool contents}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => _BookReader(
          book: edition.book,
          state: _reading,
          openContents: contents,
          onReadingChanged: () => _saveReading(edition),
        ),
      ),
    );
    _saveReading(edition);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: ConferencePageHeader(title: strings.bookTitle),
        ),
        if (_preview)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FutureBuilder<BookEdition>(
                    future: _book,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _BookPanel(
                          child: ListTile(
                            title: Text(strings.bookOpenFailed),
                            trailing: TextButton(
                              onPressed: () => setState(() => _book = _load()),
                              child: Text(strings.retry),
                            ),
                          ),
                        );
                      }
                      final edition = snapshot.data;
                      if (edition == null) {
                        return Text(strings.bookOpening);
                      }
                      return _libraryCard(context, edition);
                    },
                  ),
                  const SizedBox(height: 20),
                  _BookPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.bookEditionTitle,
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          strings.bookUnpublished,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 28),
              child: Center(
                child: SizedBox(
                  width: double.infinity,
                  child: _unpublished(context, strings),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _unpublished(BuildContext context, AppLocalizations strings) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _BookPanel(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _EdgeWrap(
            children: [
              Text(
                strings.bookEditionLabel,
                style: _mono(theme, scheme.primary),
              ),
              _BookBadge(text: strings.bookUnpublished),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              strings.bookEditionTitle,
              style: theme.textTheme.displayLarge,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            strings.bookEditionSummary,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),
          Text(
            strings.bookPending,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: null,
            icon: const Icon(Icons.download_outlined),
            label: Text(
              strings.bookDownloadUnavailable,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Widget _libraryCard(BuildContext context, BookEdition edition) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final book = edition.book;
    final available = _available;
    return _BookPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EdgeWrap(
            children: [
              _BookBadge(
                text: strings.bookAvailableOffline,
                icon: Icons.check_circle_outline,
              ),
              Text(
                'v${edition.revision} · ${(edition.bytes / 1024).round()} KB',
                style: _mono(theme, scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            strings.bookTestLabel.toUpperCase(),
            style: _mono(theme, scheme.primary),
          ),
          const SizedBox(height: 4),
          Semantics(
            header: true,
            child: Text(book.title, style: theme.textTheme.displayLarge),
          ),
          if (book.author.isNotEmpty)
            Text(
              book.author,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          if (_reading.started) ...[
            const SizedBox(height: 6),
            Text(
              strings.bookLastOpened(book.sections[_reading.section].title),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (_updates != null && available != null) ...[
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: _EdgeWrap(
                  children: [
                    Text(
                      strings.bookRevisionAvailable(available.revision),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    FilledButton(
                      onPressed: _busy ? null : () => _download(available),
                      child: Text(
                        _message == _BookStatus.updateFailed
                            ? strings.retry
                            : strings.bookUpdate,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          _BookActions(
            primary: FilledButton(
              onPressed: () => _open(edition, contents: false),
              child: Text(
                _reading.started
                    ? strings.bookContinue
                    : strings.bookReadOffline,
                textAlign: TextAlign.center,
              ),
            ),
            secondary: OutlinedButton(
              onPressed: () => _open(edition, contents: true),
              child: Text(strings.bookContents),
            ),
          ),
          if (_updates != null) ...[
            const SizedBox(height: 10),
            if (_busy)
              LinearProgressIndicator(semanticsLabel: strings.bookChecking),
            if (available == null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _busy ? null : () => _check(edition),
                  icon: const Icon(Icons.refresh),
                  label: Text(strings.bookCheckUpdates),
                ),
              ),
            if (_message case final message?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Semantics(
                  liveRegion: true,
                  child: Text(switch (message) {
                    _BookStatus.current => strings.bookCurrentTest,
                    _BookStatus.checkFailed => strings.bookCheckFailed,
                    _BookStatus.updated => strings.bookUpdated,
                    _BookStatus.updateFailed => strings.bookUpdateFailed,
                    _BookStatus.offline => strings.bookDownloadNoConnection,
                  }),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

TextStyle _mono(ThemeData theme, Color color) =>
    StitchType.mono(theme.textTheme.labelMedium).copyWith(color: color);

class _BookPanel extends StatelessWidget {
  const _BookPanel({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? scheme.surfaceContainerLow
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _BookBadge extends StatelessWidget {
  const _BookBadge({required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final color = icon == null
        ? scheme.onSurfaceVariant
        : dark
        ? const Color(0xffc7e9d8)
        : const Color(0xff174a38);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: icon == null
            ? scheme.surfaceContainerHigh
            : dark
            ? const Color(0xff244c3c)
            : const Color(0xffd5ecdf),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Wrap(
          spacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (icon != null) Icon(icon, size: 15, color: color),
            Text(
              text,
              style: theme.textTheme.labelMedium?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _EdgeWrap extends StatelessWidget {
  const _EdgeWrap({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: children,
    ),
  );
}

class _BookActions extends StatelessWidget {
  const _BookActions({required this.primary, required this.secondary});
  final Widget primary;
  final Widget secondary;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stack =
          constraints.maxWidth < 230 ||
          MediaQuery.textScalerOf(context).scale(14) > 20;
      return stack
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [primary, const SizedBox(height: 6), secondary],
            )
          : Row(
              children: [
                Expanded(child: primary),
                const SizedBox(width: 8),
                Expanded(child: secondary),
              ],
            );
    },
  );
}

class _ReadingState {
  int section = 0;
  bool started = false;
  bool serif = true;
  double size = 18;
  _ReaderTheme theme = _ReaderTheme.system;
  final bookmarks = <int>{};
  final offsets = <int, double>{};

  void resetPosition() {
    section = 0;
    started = false;
    bookmarks.clear();
    offsets.clear();
  }

  void restore(Map<String, Object?> data, BookEdition edition) {
    if (data['serif'] case final bool savedTypeface) serif = savedTypeface;
    if (data['size'] case final num savedSize
        when savedSize >= 14 && savedSize <= 30) {
      size = savedSize.toDouble();
    }
    theme =
        _ReaderTheme.values
            .where((mode) => mode.name == data['theme'])
            .firstOrNull ??
        _ReaderTheme.system;

    resetPosition();
    if (data['revision'] != edition.revision) return;
    final limit = edition.book.sections.length;
    bool validIndex(int index) => index >= 0 && index < limit;

    if (data['section'] case final int index when validIndex(index)) {
      section = index;
      started = data['started'] == true;
    }
    if (data['bookmarks'] case final List<Object?> items) {
      bookmarks.addAll(items.whereType<int>().where(validIndex));
    }
    if (data['offsets'] case final Map<String, Object?> values) {
      for (final entry in values.entries) {
        final index = int.tryParse(entry.key);
        if (index != null && validIndex(index)) {
          final value = entry.value;
          if (value is num && value >= 0 && value <= 2000000) {
            offsets[index] = value.toDouble();
          }
        }
      }
    }
  }

  Map<String, Object?> snapshot(int revision) => {
    'revision': revision,
    'section': section,
    'started': started,
    'serif': serif,
    'size': size,
    'theme': theme.name,
    'bookmarks': bookmarks.toList()..sort(),
    'offsets': {
      for (final entry in offsets.entries) '${entry.key}': entry.value,
    },
  };
}

enum _ReaderTheme { system, paper, night }

class _ChapterScrollView extends StatefulWidget {
  const _ChapterScrollView({
    required super.key,
    required this.initialOffset,
    required this.onScroll,
    required this.onScrollEnd,
    required this.padding,
    required this.children,
  });

  final double initialOffset;
  final ValueChanged<double> onScroll;
  final VoidCallback onScrollEnd;
  final EdgeInsets padding;
  final List<Widget> children;

  @override
  State<_ChapterScrollView> createState() => _ChapterScrollViewState();
}

class _ChapterScrollViewState extends State<_ChapterScrollView> {
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    _scroll = ScrollController(
      initialScrollOffset: widget.initialOffset,
      keepScrollOffset: false,
    )..addListener(_rememberOffset);
  }

  void _rememberOffset() {
    if (_scroll.hasClients && _scroll.position.hasContentDimensions) {
      widget.onScroll(
        _scroll.offset.clamp(0.0, _scroll.position.maxScrollExtent),
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollEndNotification>(
        onNotification: (event) {
          if (event.depth == 0) widget.onScrollEnd();
          return false;
        },
        child: ListView(
          controller: _scroll,
          padding: widget.padding,
          children: widget.children,
        ),
      );
}

class _BookReader extends StatefulWidget {
  const _BookReader({
    required this.book,
    required this.state,
    required this.openContents,
    required this.onReadingChanged,
    this.returnSection = false,
  });

  final EpubBook book;
  final _ReadingState state;
  final bool openContents;
  final VoidCallback onReadingChanged;
  final bool returnSection;

  @override
  State<_BookReader> createState() => _BookReaderState();
}

class _BookReaderState extends State<_BookReader> {
  _ReadingState get _state => widget.state;
  late bool _contents;

  @override
  void initState() {
    super.initState();
    _contents = widget.openContents;
    if (!_contents) _state.started = true;
  }

  void _openSection(int index) {
    if (widget.returnSection) {
      Navigator.of(context).pop(index);
      return;
    }
    setState(() {
      _state.section = index;
      _state.started = true;
      _contents = false;
    });
    widget.onReadingChanged();
  }

  Future<void> _showContents() async {
    final selected = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (context) => _BookReader(
          book: widget.book,
          state: _state,
          openContents: true,
          returnSection: true,
          onReadingChanged: widget.onReadingChanged,
        ),
      ),
    );
    if (mounted && selected != null) _openSection(selected);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final inherited = Theme.of(context);
    final theme = switch (_state.theme) {
      _ReaderTheme.system => inherited,
      _ReaderTheme.paper => inherited.copyWith(
        textTheme: inherited.textTheme.apply(
          bodyColor: const Color(0xff2e2117),
          displayColor: const Color(0xff2e2117),
        ),
        colorScheme: ColorScheme.light(
          primary:
              inherited.extension<ConferenceAppearance>()?.brand.blue ??
              ConferenceBrand.kp27.blue,
          onPrimary: Colors.white,
          surface: Color(0xfffff5e2),
          onSurface: Color(0xff2e2117),
          surfaceContainerLow: Color(0xfff9ead1),
          onSurfaceVariant: Color(0xff59483b),
          outline: Color(0xff8d7964),
          outlineVariant: Color(0xffd5bda2),
          primaryContainer: Color(0xffffebdf),
          onPrimaryContainer: Color(0xff651e24),
        ),
      ),
      _ReaderTheme.night =>
        ConferenceEdition(
          year: 2027,
          brand:
              inherited.extension<ConferenceAppearance>()?.brand ??
              ConferenceBrand.kp27,
          eventTimeOffset: Duration.zero,
        ).theme(
          Brightness.dark,
          colourBlind:
              inherited.extension<ConferenceAppearance>()?.colourBlind ?? false,
        ),
    };
    final scheme = theme.colorScheme;
    return Theme(
      data: theme,
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: scheme.surface,
          appBar: AppBar(
            backgroundColor: _contents
                ? scheme.surfaceContainerLow
                : scheme.surface,
            shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
            title: Text(
              _contents ? strings.bookContentsBookmarks : strings.book,
            ),
            titleTextStyle: theme.textTheme.titleMedium?.copyWith(
              color: scheme.onSurface,
            ),
            actions: [
              if (!_contents) ...[
                IconButton(
                  tooltip: _state.bookmarks.contains(_state.section)
                      ? strings.bookRemoveBookmark
                      : strings.bookBookmark,
                  isSelected: _state.bookmarks.contains(_state.section),
                  icon: const Icon(Icons.bookmark_border),
                  selectedIcon: Icon(Icons.bookmark, color: scheme.primary),
                  onPressed: () {
                    setState(() {
                      if (!_state.bookmarks.remove(_state.section)) {
                        _state.bookmarks.add(_state.section);
                      }
                    });
                    widget.onReadingChanged();
                  },
                ),
                IconButton(
                  tooltip: strings.bookContents,
                  icon: const Icon(Icons.toc),
                  onPressed: _showContents,
                ),
              ],
            ],
          ),
          body: SafeArea(
            top: false,
            bottom: _contents,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: _contents
                    ? _tableOfContents(context)
                    : _chapter(theme, strings),
              ),
            ),
          ),
          bottomNavigationBar: _contents ? null : _readerFooter(context, theme),
        ),
      ),
    );
  }

  Widget _tableOfContents(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bookmarks = _state.bookmarks.toList()..sort();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 30),
      children: [
        if (bookmarks.isNotEmpty) ...[
          _sectionLabel(theme, strings.bookBookmarks, colors.primary),
          const SizedBox(height: 8),
          for (final index in bookmarks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: colors.primaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: colors.primary),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: const Icon(Icons.bookmark),
                  title: Text(widget.book.sections[index].title),
                  subtitle: Text(
                    strings.bookSection(index + 1),
                    style: _mono(theme, colors.onPrimaryContainer),
                  ),
                  iconColor: colors.onPrimaryContainer,
                  textColor: colors.onPrimaryContainer,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openSection(index),
                ),
              ),
            ),
          const SizedBox(height: 18),
        ],
        _sectionLabel(theme, strings.bookChapters, colors.onSurfaceVariant),
        const SizedBox(height: 8),
        const Divider(height: 1),
        for (var index = 0; index < widget.book.sections.length; index++) ...[
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
            title: Text(
              widget.book.sections[index].title,
              style: theme.textTheme.titleMedium,
            ),
            trailing: Text(
              '${index + 1}',
              style: _mono(theme, colors.onSurfaceVariant),
            ),
            onTap: () => _openSection(index),
          ),
          const Divider(height: 1),
        ],
      ],
    );
  }

  Widget _sectionLabel(ThemeData theme, String label, Color color) => Semantics(
    header: true,
    child: Text(
      label,
      style: theme.textTheme.labelLarge?.copyWith(
        letterSpacing: 1.1,
        color: color,
      ),
    ),
  );

  Widget _chapter(ThemeData theme, AppLocalizations strings) {
    final index = _state.section;
    final book = widget.book;
    final section = book.sections[index];
    return _ChapterScrollView(
      key: ValueKey(index),
      initialOffset: _state.offsets[index] ?? 0,
      onScroll: (offset) => _state.offsets[index] = offset,
      onScrollEnd: widget.onReadingChanged,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      children: [
        Text(
          [
            strings.bookSection(index + 1),
            if (book.author.isNotEmpty) book.author,
          ].join(' · '),
          style: _mono(theme, theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          child: Text(section.title, style: theme.textTheme.displayLarge),
        ),
        const SizedBox(height: 18),
        for (final paragraph in section.paragraphs)
          if (paragraph != section.title)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: SelectableText(
                paragraph,
                style: TextStyle(
                  fontFamily: _state.serif
                      ? 'Crimson Pro'
                      : StitchType.textFamily,
                  fontFamilyFallback: _state.serif
                      ? const ['serif']
                      : const ['sans-serif'],
                  fontSize: _state.size,
                  height: 1.55,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
        const Divider(height: 1),
        _EdgeWrap(
          children: [
            TextButton(
              onPressed: index == 0 ? null : () => _openSection(index - 1),
              child: Text(strings.bookPreviousSection),
            ),
            TextButton(
              onPressed: index + 1 == book.sections.length
                  ? null
                  : () => _openSection(index + 1),
              child: Text(strings.bookNextSection),
            ),
          ],
        ),
      ],
    );
  }

  String _themeLabel(_ReaderTheme colorTheme, AppLocalizations strings) =>
      switch (colorTheme) {
        _ReaderTheme.system => strings.themeSystem,
        _ReaderTheme.paper => strings.bookWarmPaper,
        _ReaderTheme.night => strings.bookNight,
      };

  Widget _readerFooter(BuildContext context, ThemeData theme) {
    final strings = AppLocalizations.of(context)!;
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _EdgeWrap(
                    children: [
                      Text(
                        strings.bookProgress(
                          _state.section + 1,
                          widget.book.sections.length,
                        ),
                        style: _mono(theme, scheme.onSurfaceVariant),
                      ),
                      Text(
                        '${_state.serif ? strings.bookSerif : strings.bookSansSerif} · ${_themeLabel(_state.theme, strings)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      OutlinedButton(
                        onPressed: () {
                          setState(() => _state.serif = !_state.serif);
                          widget.onReadingChanged();
                        },
                        child: Text(strings.bookToggleTypeface),
                      ),
                      OutlinedButton(
                        onPressed: () => _appearance(context, sizeOnly: true),
                        child: Text(strings.bookAdjustText),
                      ),
                      OutlinedButton(
                        onPressed: () => _appearance(context),
                        child: Text(strings.themePreference),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _appearance(
    BuildContext context, {
    bool sizeOnly = false,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final strings = AppLocalizations.of(context)!;
          void change(VoidCallback change) {
            setState(change);
            update(() {});
            widget.onReadingChanged();
          }

          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              Text(
                sizeOnly ? strings.bookTextSize : strings.bookReadingAppearance,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (!sizeOnly)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final mode in _ReaderTheme.values)
                      ChoiceChip(
                        label: Text(_themeLabel(mode, strings)),
                        selected: _state.theme == mode,
                        onSelected: (_) => change(() => _state.theme = mode),
                      ),
                  ],
                )
              else
                Slider(
                  label: '${_state.size.round()}',
                  min: 14,
                  max: 30,
                  divisions: 8,
                  value: _state.size,
                  onChanged: (size) => change(() => _state.size = size),
                ),
            ],
          );
        },
      ),
    );
  }
}
