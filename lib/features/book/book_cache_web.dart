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

  @override
  Future<(int, String, Uint8List)?> read() async {
    final value = web.window.localStorage.getItem(_key);
    if (value == null || value.length > EpubBook.maxBytes * 2) return null;
    final record = jsonDecode(value);
    if (record case [
      final int revision,
      final String digest,
      final String data,
    ]) {
      return (revision, digest, base64Decode(data));
    }
    return null;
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
