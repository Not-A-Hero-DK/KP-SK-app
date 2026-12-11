abstract interface class BookCatalogCache {
  Future<String?> read();
  Future<void> write(String value);
}
