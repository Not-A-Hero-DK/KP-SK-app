import 'dart:typed_data';

import 'book_updates.dart';

BookPreviewCache createBookPreviewCache(String namespace) => _MemoryCache();

class _MemoryCache implements BookPreviewCache {
  (int, String, Uint8List)? _book;

  @override
  Future<(int, String, Uint8List)?> read() async => _book;

  @override
  Future<void> write(int revision, String sha256Hex, Uint8List bytes) async {
    _book = (revision, sha256Hex, bytes);
  }
}
