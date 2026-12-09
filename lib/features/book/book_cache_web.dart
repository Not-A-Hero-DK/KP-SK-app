import 'dart:convert';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'book_updates.dart';
import 'epub_book.dart';

BookPreviewCache createBookPreviewCache(String namespace) =>
    _BrowserCache(namespace);

class _BrowserCache implements BookPreviewCache {
  _BrowserCache(String namespace) : _key = 'kp-test-book-$namespace';

  final String _key;

  List<dynamic>? _record() {
    final value = web.window.localStorage.getItem(_key);
    if (value == null || value.length > EpubBook.maxBytes * 2) return null;
    final record = jsonDecode(value);
    return record is List<dynamic> ? record : null;
  }

  @override
  Future<(int, String, Uint8List)?> read() async {
    if (_record() case [
      final int revision,
      final String digest,
      final String data,
    ]) {
      return (revision, digest, base64Decode(data));
    }
    return null;
  }

  @override
  Future<List<BookDownload>> downloads() async {
    if (_record() case [
      final int revision,
      final String hash,
      final String data,
    ]) {
      // Stored data comes from base64Encode. Reading the list does not decode
      // or parse the EPUB just to show its actual payload size.
      final padding = data.endsWith('==') ? 2 : (data.endsWith('=') ? 1 : 0);
      return [
        (
          revision: revision,
          sha256Hex: hash,
          bytes: data.length ~/ 4 * 3 - padding,
        ),
      ];
    }
    return [];
  }

  @override
  Future<void> remove(BookDownload download) async {
    if (_record() case [final int revision, final String hash, _]
        when revision == download.revision && hash == download.sha256Hex) {
      web.window.localStorage.removeItem(_key);
    }
  }

  @override
  Future<void> write(int revision, String sha256Hex, Uint8List bytes) async {
    // Replace in a single storage write. Quota errors surface to the UI
    // without replacing the existing usable edition.
    web.window.localStorage.setItem(
      _key,
      jsonEncode([revision, sha256Hex, base64Encode(bytes)]),
    );
  }
}
