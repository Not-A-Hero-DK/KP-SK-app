import 'dart:typed_data';

abstract interface class BookCoverStore {
  Future<Uint8List?> read(String key);
  Future<void> write(String key, Uint8List bytes);
  Future<int> usage();
  Future<void> clear();
}
