import 'package:web/web.dart' as web;

import 'book_catalog_cache_contract.dart';

BookCatalogCache createBookCatalogCache(String key) => _BrowserCache(key);

class _BrowserCache implements BookCatalogCache {
  _BrowserCache(String key) : _key = 'kp-sk.book-catalog.v1.$key';

  final String _key;

  @override
  Future<String?> read() async => web.window.localStorage.getItem(_key);

  @override
  Future<void> write(String value) async =>
      web.window.localStorage.setItem(_key, value);
}
