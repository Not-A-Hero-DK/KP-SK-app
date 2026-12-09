import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'book_catalog.dart';
import 'book_catalog_cache_contract.dart';

BookCatalogCache createBookCatalogCache(String key) => _FileCache(key);

class _FileCache implements BookCatalogCache {
  _FileCache(this.key);

  final String key;

  Future<File> _file() async {
    final folder = await getApplicationSupportDirectory();
    return File.fromUri(folder.uri.resolve('kp-book-catalog-v1-$key.json'));
  }

  @override
  Future<String?> read() async {
    final file = await _file();
    if (!await file.exists() || await file.length() > bookCatalogByteLimit) {
      return null;
    }
    return file.readAsString();
  }

  @override
  Future<void> write(String value) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final staged = File('${file.path}.tmp');
    await staged.writeAsString(value, flush: true);
    await staged.rename(file.path);
  }
}
