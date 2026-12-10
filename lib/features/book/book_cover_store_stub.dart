import 'dart:typed_data';

import 'book_cover_store.dart';

BookCoverStore createBookCoverStore() => _MemoryCovers();

class _MemoryCovers implements BookCoverStore {
  final _files = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String key) async => _files[key];

  @override
  Future<void> write(String key, Uint8List bytes) async {
    _files[key] = bytes;
  }

  @override
  Future<int> usage() async =>
      _files.values.fold<int>(0, (total, bytes) => total + bytes.length);

  @override
  Future<void> clear() async => _files.clear();
}
