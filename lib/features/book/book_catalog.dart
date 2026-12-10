import 'dart:convert';

import 'package:http/http.dart' as http;

import 'book_catalog_cache_contract.dart';

const bookCatalogByteLimit = 96 * 1024;

enum BookCatalogAvailability { source, unavailable, forthcoming }

class BookCatalogEntry {
  const BookCatalogEntry({
    required this.id,
    required this.year,
    required this.title,
    required this.availability,
    this.source,
    this.pdf,
    this.coverUrl,
  });

  final String id;
  final int year;
  final String title;
  final BookCatalogAvailability availability;
  final Uri? source;
  final Uri? pdf;
  final Uri? coverUrl;
}

class BookCatalog {
  const BookCatalog._(this.revision, this.entries);

  final int revision;
  final List<BookCatalogEntry> entries;

  static final _id = RegExp(r'^[a-z0-9][a-z0-9-]{0,80}$');

  factory BookCatalog.parse(String value) {
    if (utf8.encode(value).length > bookCatalogByteLimit) {
      throw const FormatException('Book catalogue is too large.');
    }
    final json = jsonDecode(value);
    if (json is! Map ||
        json['schema'] != 1 ||
        json['revision'] is! int ||
        json['revision'] < 1 ||
        json['revision'] > 1000000000 ||
        json['books'] is! List ||
        (json['books'] as List).length > 160) {
      throw const FormatException('Invalid book catalogue header.');
    }
    final entries = <BookCatalogEntry>[];
    final ids = <String>{};
    for (final item in json['books'] as List) {
      if (item is! Map ||
          item['id'] is! String ||
          !_id.hasMatch(item['id'] as String) ||
          !ids.add(item['id'] as String) ||
          item['year'] is! int ||
          item['year'] < 1900 ||
          item['year'] > 2200 ||
          item['title'] is! String ||
          (item['title'] as String).trim().isEmpty ||
          (item['title'] as String).length > 200) {
        throw const FormatException('Invalid book catalogue entry.');
      }
      final availability = switch (item['availability']) {
        'source' => BookCatalogAvailability.source,
        'unavailable' => BookCatalogAvailability.unavailable,
        'forthcoming' => BookCatalogAvailability.forthcoming,
        _ => throw const FormatException('Invalid book availability.'),
      };
      final rawSource = item['source'];
      final source = rawSource is String && rawSource.length <= 2048
          ? Uri.tryParse(rawSource)
          : null;
      if ((rawSource != null && !isCatalogHttpsUrl(source)) ||
          (availability == BookCatalogAvailability.source && source == null)) {
        throw const FormatException('Invalid book source page.');
      }
      final rawPdf = item['pdf'];
      final pdf = rawPdf is String && rawPdf.length <= 2048
          ? Uri.tryParse(rawPdf)
          : null;
      if (rawPdf != null &&
          (availability != BookCatalogAvailability.source ||
              !isCatalogPdfUrl(pdf))) {
        throw const FormatException('Invalid direct book PDF.');
      }
      // Source remains a browser landing page, not a file.
      if (source != null &&
          (source.path.toLowerCase().endsWith('.pdf') ||
              source.path.toLowerCase().endsWith('.epub'))) {
        throw const FormatException('Expected an external book source page.');
      }
      final rawCover = item['coverUrl'];
      final cover = rawCover is String && rawCover.length <= 2048
          ? Uri.tryParse(rawCover.trim())
          : null;
      entries.add(
        BookCatalogEntry(
          id: item['id'] as String,
          year: item['year'] as int,
          title: (item['title'] as String).trim(),
          availability: availability,
          source: source,
          pdf: pdf,
          coverUrl:
              isCatalogHttpsUrl(cover) &&
                  cover!.port == 443 &&
                  !cover.hasFragment
              ? cover
              : null,
        ),
      );
    }
    entries.sort((a, b) {
      final year = b.year.compareTo(a.year);
      return year != 0 ? year : a.title.compareTo(b.title);
    });
    return BookCatalog._(json['revision'] as int, List.unmodifiable(entries));
  }
}

bool isCatalogHttpsUrl(Uri? url) =>
    url != null &&
    url.scheme == 'https' &&
    url.host.isNotEmpty &&
    url.userInfo.isEmpty;

bool isCatalogPdfUrl(Uri? url) =>
    isCatalogHttpsUrl(url) &&
    url!.port == 443 &&
    !url.hasFragment &&
    url.path.toLowerCase().endsWith('.pdf');

class BookCatalogRepository {
  const BookCatalogRepository({
    required this.loadBundled,
    this.endpoint,
    this.cache,
    this.client,
    this.loadRemoteConfig,
  });

  final Future<String> Function() loadBundled;
  final Uri? endpoint;
  final BookCatalogCache? cache;
  final http.Client? client;
  final Future<String?> Function()? loadRemoteConfig;
  static const _timeout = Duration(seconds: 10);

  bool get canRefresh =>
      loadRemoteConfig != null || isCatalogHttpsUrl(endpoint);

  Future<BookCatalog> initial() async {
    BookCatalog? stored;
    try {
      final raw = await cache?.read();
      if (raw != null) stored = BookCatalog.parse(raw);
    } catch (_) {
      // Ignore a malformed or inaccessible local catalogue.
    }
    try {
      final bundled = BookCatalog.parse(await loadBundled());
      return stored != null && stored.revision >= bundled.revision
          ? stored
          : bundled;
    } catch (_) {
      if (stored != null) return stored;
      rethrow;
    }
  }

  /// Fetches metadata only. Never resolves or downloads entries' book files.
  Future<BookCatalog> refresh(BookCatalog? previous) async {
    if (loadRemoteConfig case final load?) {
      try {
        final raw = await load().timeout(_timeout);
        if (raw != null && raw.isNotEmpty) {
          final received = BookCatalog.parse(raw);
          if (previous == null || received.revision > previous.revision) {
            return await _accept(raw, received);
          }
        }
      } catch (_) {
        // Firebase may be unavailable; try the configured HTTPS fallback.
      }
    }
    final url = endpoint;
    if (!isCatalogHttpsUrl(url) && previous != null) return previous;
    if (url == null || !isCatalogHttpsUrl(url)) {
      throw const FormatException('Invalid catalogue endpoint.');
    }
    final requestClient = client ?? http.Client();
    try {
      final request = http.Request('GET', url)..followRedirects = false;
      final response = await requestClient.send(request).timeout(_timeout);
      if (response.statusCode != 200 ||
          (response.contentLength ?? 0) > bookCatalogByteLimit) {
        throw const FormatException('Invalid catalogue response.');
      }
      final bytes = await _boundedBody(response.stream).timeout(_timeout);
      final raw = utf8.decode(bytes);
      final received = BookCatalog.parse(raw);
      if (previous != null && received.revision <= previous.revision) {
        return previous;
      }
      return await _accept(raw, received);
    } finally {
      if (client == null) requestClient.close();
    }
  }

  Future<BookCatalog> _accept(String raw, BookCatalog received) async {
    try {
      await cache?.write(raw);
    } catch (_) {
      // Metadata remains available in this session if storage is unavailable.
    }
    return received;
  }

  Future<List<int>> _boundedBody(Stream<List<int>> stream) async {
    final bytes = <int>[];
    await for (final chunk in stream.timeout(_timeout)) {
      if (bytes.length + chunk.length > bookCatalogByteLimit) {
        throw const FormatException('Catalogue response exceeded its limit.');
      }
      bytes.addAll(chunk);
    }
    return bytes;
  }
}
