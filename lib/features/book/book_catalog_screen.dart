import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/generated/app_localizations.dart';
import 'book_catalog.dart';
import 'book_catalog_cache.dart';
import 'archive_pdf_screen.dart';
import 'book_download_policy.dart';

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
    loadRemoteConfig: Firebase.apps.isEmpty ? null : _loadFirebaseCatalogue,
  );
}

Future<String?> _loadFirebaseCatalogue() async {
  final remote = FirebaseRemoteConfig.instance;
  await remote.setConfigSettings(
    RemoteConfigSettings(
      fetchTimeout: const Duration(seconds: 8),
      minimumFetchInterval: const Duration(minutes: 15),
    ),
  );
  try {
    await remote.fetchAndActivate();
  } catch (_) {
    await remote.activate();
  }
  final value = remote.getString('kp_book_catalog');
  return value.isEmpty ? null : value;
}

class BookCatalogScreen extends StatefulWidget {
  const BookCatalogScreen({
    super.key,
    this.repository,
    this.openSource,
    this.allowMobileDownloads = false,
    this.checkDownloadConnection = checkBookDownloadConnection,
  });

  final BookCatalogRepository? repository;
  final Future<bool> Function(Uri)? openSource;
  final bool allowMobileDownloads;
  final Future<BookDownloadConnection> Function() checkDownloadConnection;

  @override
  State<BookCatalogScreen> createState() => _BookCatalogScreenState();
}

class _BookCatalogScreenState extends State<BookCatalogScreen> {
  late final _repository = widget.repository ?? _configuredRepository();
  BookCatalog? _catalog;
  bool _loading = true;
  bool _refreshFailed = false;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _load();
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

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final books = _catalog?.entries ?? const <BookCatalogEntry>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(s.bookArchiveTitle),
        actions: [
          if (_repository.canRefresh)
            IconButton(
              tooltip: s.bookArchiveRefresh,
              icon: const Icon(Icons.refresh),
              onPressed: _loading || _refreshing ? null : _refresh,
            ),
        ],
      ),
      body: SafeArea(
        child: ListView.builder(
          itemCount: books.length + 1,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.bookArchiveIntro),
                    if (_loading || _refreshing)
                      LinearProgressIndicator(
                        semanticsLabel: s.bookArchiveRefresh,
                      ),
                    if (_refreshFailed)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(s.bookArchiveRefreshFailed),
                        ),
                      ),
                    if (!_loading && books.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(s.bookArchiveEmpty),
                      ),
                  ],
                ),
              );
            }
            final book = books[index - 1];
            final availability = switch (book.availability) {
              BookCatalogAvailability.source => s.bookArchiveSource,
              BookCatalogAvailability.unavailable => s.bookArchiveUnavailable,
              BookCatalogAvailability.forthcoming => s.bookArchiveForthcoming,
            };
            final source = book.source;
            if (book.pdf != null) {
              return ListTile(
                key: ValueKey('catalog-book-${book.id}'),
                title: Text(book.title),
                subtitle: Text('${book.year} · PDF'),
                trailing: const Icon(Icons.picture_as_pdf_outlined),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => ArchivePdfScreen(
                      book: book,
                      allowMobileDownloads: widget.allowMobileDownloads,
                      checkDownloadConnection: widget.checkDownloadConnection,
                      openSource: source == null
                          ? null
                          : () => _openSource(source),
                    ),
                  ),
                ),
              );
            }
            return ListTile(
              key: ValueKey('catalog-book-${book.id}'),
              title: Text(book.title),
              subtitle: Text('${book.year} · $availability'),
              trailing: source == null
                  ? null
                  : IconButton(
                      tooltip: s.bookArchiveOpenSource(book.title),
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => _openSource(source),
                    ),
            );
          },
        ),
      ),
    );
  }
}
