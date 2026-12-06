import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'book_reading_store_contract.dart';

BookReadingStore createBookReadingStore() => const _FileReadingStore();

class _FileReadingStore implements BookReadingStore {
  const _FileReadingStore();

  Future<File> _file() async {
    final folder = await getApplicationSupportDirectory();
    return File.fromUri(folder.uri.resolve('kp-test-epub-reading-v1.json'));
  }

  @override
  Future<Map<String, Object?>?> read() async {
    final file = await _file();
    if (!await file.exists() || await file.length() > 32768) return null;
    return jsonDecode(await file.readAsString()) as Map<String, Object?>;
  }

  @override
  Future<void> write(Map<String, Object?> state) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final staged = File('${file.path}.tmp');
    await staged.writeAsString(jsonEncode(state), flush: true);
    await staged.rename(file.path);
  }
}
