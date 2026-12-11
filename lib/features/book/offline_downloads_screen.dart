import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../programme/programme.dart';
import '../venue/venue_maps_screen.dart';
import 'archive_pdf_download.dart';
import 'book_updates.dart';
import 'book_cover_cache.dart';

class OfflineDownloadsScreen extends StatefulWidget {
  const OfflineDownloadsScreen({
    super.key,
    this.updates,
    this.onRemoved,
    this.programme,
    this.archiveDownloads,
    this.covers,
    this.showDeviceResources = true,
    this.edition = ConferenceEdition.kp2027,
  });

  final BookUpdates? updates;
  final VoidCallback? onRemoved;
  final ProgrammeController? programme;
  final ArchivePdfDownloads? archiveDownloads;
  final BookCoverCache? covers;
  final bool showDeviceResources;
  final ConferenceEdition edition;

  @override
  State<OfflineDownloadsScreen> createState() => _OfflineDownloadsScreenState();
}

class _OfflineDownloadsScreenState extends State<OfflineDownloadsScreen> {
  late final _archive = widget.archiveDownloads ?? ArchivePdfDownloads();
  late Future<List<BookDownload>> _downloads = _load();
  late Future<List<SavedArchivePdf>> _pdfDownloads = _loadPdf();
  bool _removing = false;
  late final _covers = widget.covers ?? bookCoverCache;
  late Future<int> _coverUsage = _covers.usage();
  bool _clearingCovers = false;
  AssetBundle? _bundle;
  Future<Set<VenueFloor>>? _floors;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.showDeviceResources) return;
    final bundle = DefaultAssetBundle.of(context);
    if (!identical(_bundle, bundle)) {
      _bundle = bundle;
      _floors = bundledVenueFloors(bundle);
    }
  }

  Future<List<BookDownload>> _load() async =>
      await widget.updates?.downloads() ?? [];

  Future<List<SavedArchivePdf>> _loadPdf() async {
    List<SavedArchivePdf> pdf;
    try {
      pdf = await _archive.downloads();
    } on MissingPluginException {
      pdf = [];
    }
    pdf.sort((a, b) => a.title.compareTo(b.title));
    return pdf;
  }

  Future<void> _remove(String name, Future<void> Function() remove) async {
    if (_removing) return;
    final s = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(s.offlineDownloadsDelete),
        content: Text(s.offlineBookDeleteNamed(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(material.cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.offlineDownloadsDelete),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _removing) return;
    setState(() => _removing = true);
    try {
      await remove();
      // Refresh the reader even if this screen was closed during deletion.
      widget.onRemoved?.call();
      if (mounted) {
        setState(() {
          _downloads = _load();
          _pdfDownloads = _loadPdf();
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.offlineDownloadsDeleteFailed)));
      }
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  Future<void> _clearCovers() async {
    if (_clearingCovers) return;
    final s = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(s.offlineClearBookCovers),
        content: Text(s.offlineClearBookCoversPrompt),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(s.offlineClearBookCovers),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _clearingCovers) return;
    setState(() => _clearingCovers = true);
    try {
      await _covers.clear();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.offlineDownloadsDeleteFailed)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _clearingCovers = false;
          _coverUsage = _covers.usage();
        });
      }
    }
  }

  Widget _coverStorage(BuildContext context, AppLocalizations s) =>
      FutureBuilder<int>(
        future: _coverUsage,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ListTile(
              leading: const Icon(Icons.image_outlined),
              title: Text(s.offlineBookCovers),
              subtitle: Text(s.offlineDownloadsError),
              trailing: TextButton(
                onPressed: () => setState(() => _coverUsage = _covers.usage()),
                child: Text(s.retry),
              ),
            );
          }
          final bytes = snapshot.data;
          return ListTile(
            leading: const Icon(Icons.image_outlined),
            title: Text(s.offlineBookCovers),
            subtitle: bytes == null ? null : Text(_fileSize(context, bytes)),
            trailing: IconButton(
              tooltip: s.offlineClearBookCovers,
              onPressed: bytes == null || bytes <= 0 || _clearingCovers
                  ? null
                  : _clearCovers,
              icon: const Icon(Icons.delete_outline),
            ),
          );
        },
      );

  String _fileSize(BuildContext context, int bytes) {
    final language = Localizations.localeOf(context).languageCode;
    final locale = language == 'nn' ? 'nb' : language;
    if (bytes < 1000) {
      return '${NumberFormat.decimalPattern(locale).format(bytes)} B';
    }
    final format = NumberFormat('#,##0.#', locale);
    return bytes < 1000000
        ? '${format.format(bytes / 1000)} kB'
        : '${format.format(bytes / 1000000)} MB';
  }

  String _programmeStatus(BuildContext context, AppLocalizations strings) {
    final cached = widget.programme?.cachedAt;
    if (cached == null) return strings.offlineNotSaved;
    final local = widget.edition.eventTime(cached);
    final material = MaterialLocalizations.of(context);
    final date = material.formatMediumDate(local);
    final time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return strings.offlineProgrammeSavedAt('$date · $time');
  }

  Widget _offlineStatus(BuildContext context, AppLocalizations strings) {
    final programme = widget.programme;
    Widget programmeStatus() => _OfflineStatusRow(
      icon: Icons.event_note_outlined,
      title: strings.programme,
      status: _programmeStatus(context, strings),
      // A cached response can legitimately contain an unpublished program.
      // The timestamp confirms only that a response was saved, not its contents.
      detail: programme?.schedulePublished == false
          ? strings.scheduleNotPublished
          : null,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                strings.offlineStatusTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 12),
            if (programme == null)
              programmeStatus()
            else
              ListenableBuilder(
                listenable: programme,
                builder: (_, _) => programmeStatus(),
              ),
            const Divider(height: 20),
            FutureBuilder<Set<VenueFloor>>(
              future: _floors,
              builder: (context, snapshot) {
                final floors = snapshot.data ?? const <VenueFloor>{};
                final status = snapshot.hasError
                    ? strings.offlineMapsStatusUnknown
                    : snapshot.connectionState != ConnectionState.done
                    ? null
                    : floors.isEmpty
                    ? strings.offlineMapsUnavailable
                    : kIsWeb
                    ? strings.offlineMapsInWebBuild
                    : floors.length == VenueFloor.floorPlans.length
                    ? strings.offlineMapsIncluded
                    : strings.offlineMapsPartial;
                return _OfflineStatusRow(
                  icon: Icons.map_outlined,
                  title: strings.offlineVenueMaps,
                  status: status,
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
        title: Text(s.settingsOfflineDownloads),
        backgroundColor: theme.colorScheme.surfaceContainerLow,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: FutureBuilder<List<BookDownload>>(
              future: _downloads,
              builder: (context, snapshot) {
                final epub = snapshot.data ?? const <BookDownload>[];
                return FutureBuilder<List<SavedArchivePdf>>(
                  future: _pdfDownloads,
                  builder: (context, archive) {
                    final pdf = archive.data ?? const <SavedArchivePdf>[];
                    final loading =
                        snapshot.connectionState != ConnectionState.done ||
                        archive.connectionState != ConnectionState.done;
                    final fileSize = _fileSize(
                      context,
                      epub.fold(0, (total, file) => total + file.bytes) +
                          pdf.fold(0, (total, file) => total + file.bytes),
                    );
                    final sizeLabel = s.offlineBookStorageUsage(fileSize);
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                      children: [
                        Card(
                          color: theme.colorScheme.primaryContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    s.offlineBookStorage,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color:
                                          theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                                if (!loading &&
                                    !snapshot.hasError &&
                                    !archive.hasError)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      sizeLabel,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onPrimaryContainer,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (loading)
                          Text(s.bookOpening)
                        else if (snapshot.hasError) ...[
                          Text(s.offlineDownloadsError),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton(
                              onPressed: () =>
                                  setState(() => _downloads = _load()),
                              child: Text(s.retry),
                            ),
                          ),
                        ] else ...[
                          if (archive.hasError)
                            TextButton(
                              onPressed: () =>
                                  setState(() => _pdfDownloads = _loadPdf()),
                              child: Text(
                                '${s.offlineDownloadsError} ${s.retry}',
                              ),
                            ),
                          if (epub.isEmpty && pdf.isEmpty && !archive.hasError)
                            Text(s.offlineDownloadsEmpty),
                          for (final download in epub)
                            Card(
                              child: ListTile(
                                leading: const Icon(Icons.menu_book_outlined),
                                title: Text(s.bookEditionTitle),
                                subtitle: Text(
                                  'v${download.revision} · ${_fileSize(context, download.bytes)}',
                                ),
                                trailing: IconButton(
                                  tooltip: s.offlineDownloadsDelete,
                                  onPressed: _removing
                                      ? null
                                      : () => _remove(
                                          s.bookEditionTitle,
                                          () => widget.updates!.removeDownload(
                                            download,
                                          ),
                                        ),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ),
                            ),
                          for (final download in pdf)
                            Card(
                              child: ListTile(
                                leading: const Icon(
                                  Icons.picture_as_pdf_outlined,
                                ),
                                title: Text(download.title),
                                subtitle: Text(
                                  'PDF · ${_fileSize(context, download.bytes)}',
                                ),
                                trailing: IconButton(
                                  tooltip: s.offlineDownloadsDelete,
                                  onPressed: _removing
                                      ? null
                                      : () => _remove(
                                          download.title,
                                          () => _archive.remove(download.id),
                                        ),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ),
                            ),
                        ],
                        if (widget.showDeviceResources) ...[
                          const SizedBox(height: 16),
                          if (!kIsWeb) Card(child: _coverStorage(context, s)),
                          _offlineStatus(context, s),
                        ],
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflineStatusRow extends StatelessWidget {
  const _OfflineStatusRow({
    required this.icon,
    required this.title,
    required this.status,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String? status;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(icon, size: 20)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              for (final label in [status, detail].nonNulls) ...[
                const SizedBox(height: 3),
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
