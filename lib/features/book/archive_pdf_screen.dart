import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/generated/app_localizations.dart';
import 'book_catalog.dart';

Future<bool> confirmArchiveMobileDownload(BuildContext context) async {
  final s = AppLocalizations.of(context)!;
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(s.bookDownloadMobileTitle),
          content: Text(s.bookDownloadMobileMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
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

typedef _ContentEntry = ({String title, PdfDest? dest, int depth});
typedef _PdfContents = ({List<_ContentEntry> entries, int? contentsPage});

bool _isLocalDestination(PdfDest? dest, int pages) =>
    dest != null && dest.pageNumber >= 1 && dest.pageNumber <= pages;

Iterable<_ContentEntry> _outlineEntries(
  List<PdfOutlineNode> nodes,
  int pages, [
  int depth = 0,
]) sync* {
  for (final node in nodes) {
    final dest = _isLocalDestination(node.dest, pages) ? node.dest : null;
    final children = _outlineEntries(node.children, pages, depth + 1).toList();
    if (dest != null || children.isNotEmpty) {
      yield (title: node.title.trim(), dest: dest, depth: depth);
      yield* children;
    }
  }
}

final _contentsHeading = RegExp(
  r'^\s*(table of contents|contents|indholdsfortegnelse|innehållsförteckning|innholdsfortegnelse|innhaldsliste|sisällys|sisällysluettelo)\s*$',
  caseSensitive: false,
);

Future<_PdfContents> _readPdfContents(PdfDocument document) async {
  final pages = document.pages.length;
  final outline = _outlineEntries(await document.loadOutline(), pages).toList();
  if (outline.isNotEmpty) return (entries: outline, contentsPage: null);

  // An exported book can have clickable entries without a PDF outline.
  // Read only early, contiguous contents pages, using the file's actual links.
  final entries = <_ContentEntry>[];
  int? contentsPage;

  final frontPages = List.generate(pages < 8 ? pages : 8, (index) => index + 1);
  final unloaded = frontPages
      .where((number) => !document.pages[number - 1].isLoaded)
      .toList();
  if (unloaded.isNotEmpty) {
    await document.loadPageMetadata(pageNumbers: unloaded);
  }
  final frontLinks = await Future.wait(
    frontPages.map(
      (number) =>
          document.pages[number - 1].loadLinks(enableAutoLinkDetection: false),
    ),
  );
  for (final number in frontPages) {
    final page = document.pages[number - 1];
    final links =
        frontLinks[number - 1]
            .where(
              (link) =>
                  _isLocalDestination(link.dest, pages) &&
                  link.dest!.pageNumber > number &&
                  link.rects.isNotEmpty,
            )
            .toList()
          ..sort((a, b) {
            final row = b.rects.first.top.compareTo(a.rects.first.top);
            return row != 0
                ? row
                : a.rects.first.left.compareTo(b.rects.first.left);
          });
    if (links.isEmpty) {
      if (contentsPage != null) break;
      continue;
    }

    final raw = await page.loadText();

    if (contentsPage == null) {
      final isContents =
          raw?.fullText
              .split(RegExp(r'[\r\n]+'))
              .take(8)
              .any(_contentsHeading.hasMatch) ??
          false;
      if (!isContents) continue;
      contentsPage = number;
    }
    if (raw == null) break;
    for (final link in links) {
      final label = StringBuffer();
      var last = -1;
      for (
        var i = 0;
        i < raw.charRects.length && i < raw.fullText.length;
        i++
      ) {
        if (!link.rects.any(
          (rect) => rect.containsPoint(raw.charRects[i].center),
        )) {
          continue;
        }
        if (last >= 0 && last + 1 < i) label.write(' ');
        label.writeCharCode(raw.fullText.codeUnitAt(i));
        last = i;
      }
      final dest = link.dest!;
      final title = label
          .toString()
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim()
          .replaceFirst(RegExp(' ${dest.pageNumber}\$'), '');
      if (title.isNotEmpty &&
          !entries.any((e) => e.title == title && e.dest == dest)) {
        entries.add((title: title, dest: dest, depth: 0));
      }
    }
  }

  return (entries: entries, contentsPage: contentsPage);
}

/// Reader for bytes already saved on this device. No network request is made.
class ArchivePdfReader extends StatefulWidget {
  const ArchivePdfReader({super.key, required this.book, required this.pdf})
    : assert(pdf != null),
      path = null;

  const ArchivePdfReader.file({
    super.key,
    required this.book,
    required this.path,
  }) : assert(path != null),
       pdf = null;

  final BookCatalogEntry book;
  final Uint8List? pdf;
  final String? path;

  @override
  State<ArchivePdfReader> createState() => _ArchivePdfReaderState();
}

class _ArchivePdfReaderState extends State<ArchivePdfReader> {
  final _viewer = PdfViewerController();
  late final _search = PdfTextSearcher(_viewer, useCompactText: true);
  final _searchFocus = FocusNode();
  bool _showSearch = false;
  String _query = '';
  Timer? _searchDebounce;
  int _page = 1;
  int _pages = 0;
  Future<_PdfContents?>? _contents;
  bool _enablePageLinks = false;

  void _reportPage(int page, {int? count}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (_page == page && (count == null || _pages == count))) {
        return;
      }
      setState(() {
        _page = page;
        if (count != null) _pages = count;
      });
    });
  }

  void _followPdfLink(PdfLink link) {
    if (_isLocalDestination(link.dest, _pages)) {
      unawaited(_viewer.goToDest(link.dest));
    }
  }

  Future<void> _showContents(AppLocalizations s) async {
    _searchFocus.unfocus();
    final list = _contents ??= Future<_PdfContents?>.sync(
      () => _viewer.useDocument<_PdfContents>(_readPdfContents),
    );
    final target = await showModalBottomSheet<PdfDest>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .82,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              ListTile(
                title: Text(s.bookContents),
                trailing: IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonLabel,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: FutureBuilder<_PdfContents?>(
                  future: list,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final contents = snapshot.data;
                    final entries =
                        contents?.entries ?? const <_ContentEntry>[];
                    final page = contents?.contentsPage;
                    if (entries.isEmpty && page == null) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            snapshot.hasError
                                ? s.bookPdfContentsError
                                : s.bookPdfNoContents,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }
                    return ListView.builder(
                      itemCount: entries.length + (page == null ? 0 : 1),
                      itemBuilder: (context, index) {
                        if (page != null && index == 0) {
                          return ListTile(
                            leading: const Icon(Icons.menu_book_outlined),
                            title: Text(s.bookPdfOriginalContents),
                            onTap: () => Navigator.pop(
                              context,
                              PdfDest(page, PdfDestCommand.fit, null),
                            ),
                          );
                        }
                        final entry = entries[index - (page == null ? 0 : 1)];
                        final dest = entry.dest;
                        return ListTile(
                          contentPadding: EdgeInsetsDirectional.only(
                            start: 16.0 + 12 * entry.depth.clamp(0, 3),
                            end: 16,
                          ),
                          title: Text(
                            entry.title.isNotEmpty
                                ? entry.title
                                : s.bookChapters,
                          ),
                          trailing: dest == null
                              ? null
                              : Text('${dest.pageNumber}'),
                          onTap: dest == null
                              ? null
                              : () => Navigator.pop(context, dest),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || target == null) return;
    if (_showSearch) _closeSearch();
    if (!_enablePageLinks &&
        (await list)?.contentsPage == target.pageNumber &&
        mounted) {
      setState(() => _enablePageLinks = true);
    }
    if (!mounted) return;
    if (!await _viewer.goToDest(target) && mounted) {
      await _viewer.goToPage(pageNumber: target.pageNumber);
    }
  }

  void _updateSearch(String value) {
    final query = value.trim();
    if (_query == query) return;
    setState(() => _query = query);
    _search.resetTextSearch();
    _searchDebounce?.cancel();
    if (query.isNotEmpty) {
      _searchDebounce = Timer(const Duration(milliseconds: 300), _startSearch);
    }
  }

  void _startSearch() {
    _searchDebounce?.cancel();
    if (_query.isEmpty) return;
    _search.startTextSearch(_query, searchImmediately: true);
    setState(() {});
  }

  void _closeSearch() {
    _searchDebounce?.cancel();
    _searchFocus.unfocus();
    _search.resetTextSearch();
    setState(() {
      _showSearch = false;
      _query = '';
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Widget _searchBar(BuildContext context, AppLocalizations s) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          children: [
            TextField(
              focusNode: _searchFocus,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _updateSearch,
              onSubmitted: (value) {
                _updateSearch(value);
                _startSearch();
                _searchFocus.unfocus();
              },
              decoration: InputDecoration(
                hintText: s.bookPdfSearch,
                prefixIcon: const Icon(Icons.search),
              ),
            ),
            if (_query.isNotEmpty)
              ListenableBuilder(
                listenable: _search,
                builder: (context, _) {
                  final count = _search.matches.length;
                  final index = _search.currentIndex;
                  final inProgress =
                      _search.isSearching ||
                      (_searchDebounce?.isActive ?? false);
                  final status = _search.searchError != null
                      ? s.bookPdfSearchFailed
                      : index != null
                      ? s.bookPdfMatchCount(index + 1, count)
                      : inProgress
                      ? s.bookPdfSearching
                      : s.bookPdfNoMatches;
                  return Row(
                    children: [
                      Expanded(
                        child: Text(status, style: theme.textTheme.bodySmall),
                      ),
                      IconButton(
                        tooltip: s.bookPdfPrevMatch,
                        onPressed: index != null && index > 0
                            ? () => _search.goToPrevMatch()
                            : null,
                        icon: const Icon(Icons.keyboard_arrow_up),
                      ),
                      IconButton(
                        tooltip: s.bookPdfNextMatch,
                        onPressed: index != null && index + 1 < count
                            ? () => _search.goToNextMatch()
                            : null,
                        icon: const Icon(Icons.keyboard_arrow_down),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: s.bookContents,
            icon: const Icon(Icons.format_list_bulleted),
            onPressed: _pages == 0 ? null : () => _showContents(s),
          ),
          IconButton(
            tooltip: _showSearch ? s.bookPdfCloseSearch : s.bookPdfSearch,
            onPressed: _pages == 0
                ? null
                : _showSearch
                ? _closeSearch
                : () => setState(() => _showSearch = true),
            icon: Icon(_showSearch ? Icons.close : Icons.search),
          ),
        ],
        backgroundColor: theme.colorScheme.surfaceContainerLow,
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_showSearch) _searchBar(context, s),
            Expanded(
              child: PdfViewer(
                widget.path == null
                    ? PdfDocumentRefData(
                        widget.pdf!,
                        sourceName: widget.book.id,
                      )
                    : PdfDocumentRefFile(widget.path!),
                controller: _viewer,
                params: PdfViewerParams(
                  backgroundColor: theme.colorScheme.surfaceContainerHigh,
                  pagePaintCallbacks: [_search.pageTextMatchPaintCallback],
                  linkHandlerParams: !_enablePageLinks
                      ? null
                      : PdfLinkHandlerParams(
                          onLinkTap: _followPdfLink,
                          enableAutoLinkDetection: false,
                        ),
                  onPageChanged: (page) {
                    if (page != null) _reportPage(page);
                  },
                  onViewerReady: (document, controller) => _reportPage(
                    controller.pageNumber ?? 1,
                    count: document.pages.length,
                  ),
                ),
              ),
            ),
            if (_pages > 0)
              Material(
                color: theme.colorScheme.surfaceContainerLow,
                child: SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        IconButton(
                          tooltip: s.bookPdfPreviousPage,
                          onPressed: _page <= 1
                              ? null
                              : () => _viewer.goToPage(pageNumber: _page - 1),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Text(s.bookPdfPageNumber(_page, _pages)),
                        IconButton(
                          tooltip: s.bookPdfNextPage,
                          onPressed: _page >= _pages
                              ? null
                              : () => _viewer.goToPage(pageNumber: _page + 1),
                          icon: const Icon(Icons.chevron_right),
                        ),
                        IconButton(
                          tooltip: s.zoomOutMap,
                          onPressed: () => _viewer.zoomDown(),
                          icon: const Icon(Icons.zoom_out),
                        ),
                        IconButton(
                          tooltip: s.zoomInMap,
                          onPressed: () => _viewer.zoomUp(),
                          icon: const Icon(Icons.zoom_in),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
