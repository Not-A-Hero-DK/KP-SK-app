import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'book_cache_factory.dart';
import 'epub_book.dart';

class BookEdition {
  const BookEdition(this.revision, this.bytes, this.book);

  final int revision;
  final int bytes;
  final EpubBook book;
}

class BookRevision {
  const BookRevision(this.revision, this.url, this.bytes, this.sha256Hex);

  final int revision;
  final Uri url;
  final int bytes;
  final String sha256Hex;
}

/// Metadata for a file the app downloaded, not a bundled book or map.
typedef BookDownload = ({int revision, String sha256Hex, int bytes});

abstract interface class BookPreviewCache {
  Future<(int, String, Uint8List)?> read();
  Future<void> write(int revision, String sha256Hex, Uint8List bytes);
  Future<List<BookDownload>> downloads();
  Future<void> remove(BookDownload download);
}

/// Manual download and update path for a configured edition. The existing offline copy is only
/// replaced after size, checksum and EPUB validation complete.
class BookUpdates {
  BookUpdates(Uri? url, {BookPreviewCache? cache, this.client})
    : _url = url,
      _cache =
          cache ??
          createBookPreviewCache(
            sha256
                .convert(utf8.encode(url.toString()))
                .toString()
                .substring(0, 24),
          );

  final Uri? _url;
  final BookPreviewCache _cache;
  final http.Client? client;
  static const _timeout = Duration(seconds: 15);
  static final _digestPattern = RegExp(r'^[a-f0-9]{64}$');

  Future<List<BookDownload>> downloads() => _cache.downloads();

  Future<void> removeDownload(BookDownload download) => _cache.remove(download);

  Future<BookEdition?> loadOffline() async {
    try {
      final stored = await _cache.read();
      if (stored == null) return null;
      final (revision, expectedHash, bytes) = stored;
      if (revision <= 0 ||
          bytes.length > EpubBook.maxBytes ||
          sha256.convert(bytes).toString() != expectedHash) {
        return null;
      }
      final book = await compute(EpubBook.read, bytes);
      return BookEdition(revision, bytes.length, book);
    } catch (_) {
      // An unreadable cache does not block another download.
      return null;
    }
  }

  Future<BookRevision?> check(int currentRevision) async {
    final url = _url;
    if (url == null || !_allowed(url)) {
      throw const FormatException('Invalid book manifest URL.');
    }
    final payload = jsonDecode(utf8.decode(await _fetch(url, 16 * 1024)));
    if (payload case {
      'schema': 1,
      'revision': final int revision,
      'url': final String content,
      'bytes': final int bytes,
      'sha256': final String digest,
    }) {
      final target = url.resolve(content);
      if (revision <= 0 ||
          revision > 1000000000 ||
          !_allowed(target) ||
          target.origin != url.origin ||
          bytes <= 0 ||
          bytes > EpubBook.maxBytes ||
          !_digestPattern.hasMatch(digest)) {
        throw const FormatException('Invalid EPUB revision.');
      }
      if (revision <= currentRevision) return null;
      return BookRevision(revision, target, bytes, digest);
    }
    throw const FormatException('Invalid book manifest.');
  }

  Future<BookEdition> download(BookRevision revision) async {
    final bytes = await _fetch(revision.url, revision.bytes);
    if (bytes.length != revision.bytes ||
        sha256.convert(bytes).toString() != revision.sha256Hex) {
      throw const FormatException('The downloaded EPUB did not verify.');
    }
    final book = await compute(EpubBook.read, bytes);
    await _cache.write(revision.revision, revision.sha256Hex, bytes);
    return BookEdition(revision.revision, bytes.length, book);
  }

  Future<Uint8List> _fetch(Uri url, int limit) async {
    final requestClient = client ?? http.Client();
    try {
      final request = http.Request('GET', url)..followRedirects = false;
      final response = await requestClient.send(request).timeout(_timeout);
      if (response.statusCode != 200 || (response.contentLength ?? 0) > limit) {
        throw const FormatException('Invalid download response.');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(_timeout)) {
        if (builder.length + chunk.length > limit) {
          throw const FormatException('Book download exceeded its size limit.');
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      if (client == null) requestClient.close();
    }
  }

  static bool _allowed(Uri url) {
    if (!url.hasAuthority ||
        url.host.isEmpty ||
        url.hasFragment ||
        url.userInfo.isNotEmpty) {
      return false;
    }
    return url.scheme == 'https' ||
        (url.scheme == 'http' &&
            const {
              'localhost',
              '127.0.0.1',
              '::1',
              '10.0.2.2',
            }.contains(url.host));
  }
}
