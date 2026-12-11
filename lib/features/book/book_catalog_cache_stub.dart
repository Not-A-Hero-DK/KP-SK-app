import 'book_catalog_cache_contract.dart';

BookCatalogCache createBookCatalogCache(String key) => _NullCache();

class _NullCache implements BookCatalogCache {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}
