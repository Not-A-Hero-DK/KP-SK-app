import 'dart:typed_data';

import 'book_updates.dart';

BookPreviewCache createBookPreviewCache(String namespace) => _MemoryCache();

class _MemoryCache implements BookPreviewCache {
  (int, String, Uint8List)? _book;

  @override
  Future<(int, String, Uint8List)?> read() async => _book;

  @override
  Future<List<BookDownload>> downloads() async => [
    if (_book case (final revision, final hash, final bytes))
      (revision: revision, sha256Hex: hash, bytes: bytes.length),
  ];

  @override
  Future<void> remove(BookDownload download) async {
    if (_book case (final revision, final hash, _)
        when revision == download.revision && hash == download.sha256Hex) {
      _book = null;
    }
  }

  @override
  Future<void> write(int revision, String sha256Hex, Uint8List bytes) async {
    _book = (revision, sha256Hex, bytes);
  }
}
