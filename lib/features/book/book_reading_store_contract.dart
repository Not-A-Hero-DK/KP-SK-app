/// Local-only reader settings and position for the test EPUB.
abstract interface class BookReadingStore {
  Future<Map<String, Object?>?> read();
  Future<void> write(Map<String, Object?> state);
}
