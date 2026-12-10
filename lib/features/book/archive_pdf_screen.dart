import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/generated/app_localizations.dart';
import 'archive_pdf_download.dart';
import 'book_catalog.dart';
import 'book_download_policy.dart';

class ArchivePdfScreen extends StatefulWidget {
  const ArchivePdfScreen({
    super.key,
    required this.book,
    required this.allowMobileDownloads,
    required this.checkDownloadConnection,
    this.downloads,
    this.openSource,
  });

  final BookCatalogEntry book;
  final bool allowMobileDownloads;
  final Future<BookDownloadConnection> Function() checkDownloadConnection;
  final ArchivePdfDownloads? downloads;
  final Future<void> Function()? openSource;

  @override
  State<ArchivePdfScreen> createState() => _ArchivePdfScreenState();
}

class _ArchivePdfScreenState extends State<ArchivePdfScreen> {
  late final _downloads = widget.downloads ?? ArchivePdfDownloads();
  Uint8List? _pdf;
  bool _saved = false;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkOffline();
  }

  Future<void> _checkOffline() async {
    try {
      final saved = await _downloads.contains(widget.book.id);
      if (mounted) setState(() => _saved = saved);
    } catch (_) {
      // Unavailable storage does not prevent opening the original source.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmMobile(AppLocalizations s) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: Text(s.bookDownloadMobileTitle),
            content: Text(s.bookDownloadMobileMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(
                  MaterialLocalizations.of(context).cancelButtonLabel,
                ),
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

  Future<void> _open() async {
    if (_busy) return;
    final s = AppLocalizations.of(context)!;
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      var pdf = _saved ? await _downloads.read(widget.book.id) : null;
      if (!mounted) return;
      if (pdf == null) {
        final connection = await widget.checkDownloadConnection();
        if (!mounted) return;
        final decision = bookDownloadDecision(
          connection,
          allowMobileDownloads: widget.allowMobileDownloads,
          manual: true,
        );
        if (decision == BookDownloadDecision.offline) {
          setState(() => _error = s.bookDownloadNoConnection);
          return;
        }
        if (decision == BookDownloadDecision.confirm &&
            (!await _confirmMobile(s) || !mounted)) {
          return;
        }
        pdf = await _downloads.download(widget.book);
      }
      if (mounted) {
        setState(() {
          _saved = true;
          _pdf = pdf;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = s.bookUpdateFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    if (_busy) return;
    final s = AppLocalizations.of(context)!;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.offlineDownloadsDelete),
        content: Text(s.offlineDownloadsDeleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.offlineDownloadsDelete),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _downloads.remove(widget.book.id);
      if (mounted) {
        setState(() {
          _saved = false;
          _pdf = null;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = s.offlineDownloadsDeleteFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final pdf = _pdf;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.title),
        actions: [
          if (_saved)
            IconButton(
              tooltip: s.offlineDownloadsDelete,
              onPressed: _busy ? null : _remove,
              icon: const Icon(Icons.delete_outline),
            ),
          if (widget.openSource != null)
            IconButton(
              tooltip: s.bookArchiveOpenSource(widget.book.title),
              onPressed: widget.openSource,
              icon: const Icon(Icons.open_in_new),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_busy) LinearProgressIndicator(semanticsLabel: s.bookOpening),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Semantics(liveRegion: true, child: Text(error)),
              ),
            Expanded(
              child: pdf != null
                  ? PdfViewer.data(pdf, sourceName: widget.book.id)
                  : Center(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _open,
                        icon: Icon(
                          _saved
                              ? Icons.picture_as_pdf_outlined
                              : Icons.download_outlined,
                        ),
                        label: Text(
                          _saved
                              ? s.bookArchiveReadPdf
                              : '${s.bookDownload} PDF',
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
