import 'dart:typed_data';

import 'pdf_archive_store_contract.dart';

PdfArchiveStore createPdfArchiveStore() => _MemoryStore();

class _MemoryStore implements PdfArchiveStore {
  final _files = <String, (SavedArchivePdf, Uint8List)>{};
  @override
  Future<bool> contains(String key) async => _files.containsKey(key);
  @override
  Future<Uint8List?> read(String key) async => _files[key]?.$2;
  @override
  Future<void> write(String key, SavedArchivePdf info, Uint8List bytes) async {
    _files[key] = (info, bytes);
  }

  @override
  Future<void> remove(String key) async => _files.remove(key);
  @override
  Future<List<SavedArchivePdf>> downloads() async =>
      _files.values.map((entry) => entry.$1).toList();
}
