import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import 'book_updates.dart';
import 'epub_book.dart';

class BookScreen extends StatefulWidget {
  const BookScreen({super.key, this.preview});

  static const previewEnabled = bool.fromEnvironment(
    'KP_BOOK_PREVIEW',
    defaultValue: kDebugMode,
  );

  /// Tests can exercise both the unpublished and preview branches.
  final bool? preview;

  @override
  State<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends State<BookScreen> {
  static const _manifestUrl = String.fromEnvironment('KP_BOOK_MANIFEST_URL');

  final _reading = _ReadingState();
  late final BookUpdates? _updates;
  Future<BookEdition>? _book;
  BookRevision? _available;
  String? _message;
  bool _busy = false;

  bool get _preview => widget.preview ?? BookScreen.previewEnabled;

  @override
  void initState() {
    super.initState();
    _updates = _preview && _manifestUrl.isNotEmpty
        ? BookUpdates(Uri.tryParse(_manifestUrl))
        : null;
    if (_preview) _book = _load();
  }

  Future<BookEdition> _load() async {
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
        if (revision == null) _message = 'This is the newest test edition.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Could not check for updates. The offline copy is still available.',
        );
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
      final edition = await _updates!.download(revision);
      if (!mounted) return;
      setState(() {
        _available = null;
        _book = Future.value(edition);
        // Section order can change between editions.
        _reading.section = 0;
        _reading.bookmarks.clear();
        _reading.started = false;
        _message = 'Updated and saved for offline reading.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Could not save this update. The offline copy is still available.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(EpubBook book, {required bool contents}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) =>
            _BookReader(book: book, state: _reading, openContents: contents),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _preview
                      ? 'DIGITAL EDITION · EPUB PREVIEW'
                      : strings.mainEvent.toUpperCase(),
                  style: _mono(theme, scheme.primary),
                ),
                const SizedBox(height: 4),
                Semantics(
                  header: true,
                  child: Text(
                    strings.bookTitle,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
              ],
            ),
          ),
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
                            title: const Text(
                              'The offline test book could not be opened.',
                            ),
                            trailing: TextButton(
                              onPressed: () => setState(() => _book = _load()),
                              child: Text(strings.retry),
                            ),
                          ),
                        );
                      }
                      final edition = snapshot.data;
                      if (edition == null) {
                        return const Text('Opening offline book.');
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
                          'The Knudepunkt 2027 Book',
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
              Text('2027 Edition', style: _mono(theme, scheme.primary)),
              _BookBadge(text: strings.bookUnpublished),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              'The Knudepunkt 2027 Book',
              style: theme.textTheme.displayLarge,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Essays, design reflections and community perspectives from Spaceship Knudepunkt.',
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
              const _BookBadge(
                text: 'Available offline',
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
            'TEST EPUB · NOT THE CONFERENCE BOOK',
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
              'Last opened: ${book.sections[_reading.section].title}',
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
                      'Test revision v${available.revision} available',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    FilledButton(
                      onPressed: _busy ? null : () => _download(available),
                      child: const Text('Update'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          _BookActions(
            primary: FilledButton(
              onPressed: () => _open(book, contents: false),
              child: Text(
                _reading.started ? 'Continue reading' : 'Read offline',
                textAlign: TextAlign.center,
              ),
            ),
            secondary: OutlinedButton(
              onPressed: () => _open(book, contents: true),
              child: const Text('Contents'),
            ),
          ),
          if (_updates != null) ...[
            const SizedBox(height: 10),
            if (_busy)
              const LinearProgressIndicator(
                semanticsLabel: 'Checking or downloading test EPUB',
              ),
            if (available == null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _busy ? null : () => _check(edition),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Check for updates'),
                ),
              ),
            if (_message case final message?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Semantics(liveRegion: true, child: Text(message)),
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
}

enum _ReaderTheme { system, paper, night }

class _BookReader extends StatefulWidget {
  const _BookReader({
    required this.book,
    required this.state,
    required this.openContents,
  });

  final EpubBook book;
  final _ReadingState state;
  final bool openContents;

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
    setState(() {
      _state.section = index;
      _state.started = true;
      _contents = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final inherited = Theme.of(context);
    final theme = switch (_state.theme) {
      _ReaderTheme.system => inherited,
      _ReaderTheme.paper => inherited.copyWith(
        textTheme: inherited.textTheme.apply(
          bodyColor: const Color(0xff2e2117),
          displayColor: const Color(0xff2e2117),
        ),
        colorScheme: const ColorScheme.light(
          primary: Color(0xff820012),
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
      _ReaderTheme.night => inherited.copyWith(
        textTheme: inherited.textTheme.apply(
          bodyColor: const Color(0xffede0d7),
          displayColor: const Color(0xffede0d7),
        ),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xffffb3ae),
          onPrimary: Color(0xff68000c),
          surface: Color(0xff18120d),
          onSurface: Color(0xffede0d7),
          surfaceContainerLow: Color(0xff201a15),
          onSurfaceVariant: Color(0xffd0c4bc),
          outline: Color(0xffa98987),
          outlineVariant: Color(0xff5a413f),
          primaryContainer: Color(0xff410005),
          onPrimaryContainer: Color(0xffffdad7),
        ),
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
            title: Text(_contents ? 'Contents & bookmarks' : 'Book'),
            titleTextStyle: theme.textTheme.titleMedium?.copyWith(
              color: scheme.onSurface,
            ),
            actions: [
              if (!_contents) ...[
                IconButton(
                  tooltip: _state.bookmarks.contains(_state.section)
                      ? 'Remove bookmark'
                      : 'Bookmark',
                  isSelected: _state.bookmarks.contains(_state.section),
                  icon: const Icon(Icons.bookmark_border),
                  selectedIcon: Icon(Icons.bookmark, color: scheme.primary),
                  onPressed: () => setState(() {
                    if (!_state.bookmarks.remove(_state.section)) {
                      _state.bookmarks.add(_state.section);
                    }
                  }),
                ),
                IconButton(
                  tooltip: 'Contents',
                  icon: const Icon(Icons.toc),
                  onPressed: () => setState(() => _contents = true),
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
                child: _contents ? _tableOfContents(context) : _chapter(theme),
              ),
            ),
          ),
          bottomNavigationBar: _contents ? null : _readerFooter(context, theme),
        ),
      ),
    );
  }

  Widget _tableOfContents(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bookmarks = _state.bookmarks.toList()..sort();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 30),
      children: [
        if (bookmarks.isNotEmpty) ...[
          _sectionLabel(theme, 'Bookmarks', colors.primary),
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
                    'Section ${index + 1}',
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
        _sectionLabel(theme, 'Chapters', colors.onSurfaceVariant),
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

  Widget _chapter(ThemeData theme) {
    final index = _state.section;
    final book = widget.book;
    final section = book.sections[index];
    return ListView(
      key: ValueKey(index),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      children: [
        Text(
          [
            'Section ${index + 1}',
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
                      ? StitchType.displayFamily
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
              child: const Text('Previous section'),
            ),
            TextButton(
              onPressed: index + 1 == book.sections.length
                  ? null
                  : () => _openSection(index + 1),
              child: const Text('Next section'),
            ),
          ],
        ),
      ],
    );
  }

  String _themeLabel(_ReaderTheme colorTheme) => switch (colorTheme) {
    _ReaderTheme.system => 'System',
    _ReaderTheme.paper => 'Warm paper',
    _ReaderTheme.night => 'Night',
  };

  Widget _readerFooter(BuildContext context, ThemeData theme) {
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
                        'Section ${_state.section + 1} of ${widget.book.sections.length}',
                        style: _mono(theme, scheme.onSurfaceVariant),
                      ),
                      Text(
                        '${_state.serif ? 'Serif' : 'Sans-serif'} · ${_themeLabel(_state.theme)}',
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
                        onPressed: () =>
                            setState(() => _state.serif = !_state.serif),
                        child: const Text('Serif / Sans'),
                      ),
                      OutlinedButton(
                        onPressed: () => _appearance(context, sizeOnly: true),
                        child: const Text('Text A− / A+'),
                      ),
                      OutlinedButton(
                        onPressed: () => _appearance(context),
                        child: const Text('Theme'),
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
          void change(VoidCallback change) {
            setState(change);
            update(() {});
          }

          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              Text(
                sizeOnly ? 'Text size' : 'Reading appearance',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (!sizeOnly)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final mode in _ReaderTheme.values)
                      ChoiceChip(
                        label: Text(_themeLabel(mode)),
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
