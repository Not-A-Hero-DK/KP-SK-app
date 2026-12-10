import 'dart:typed_data';

typedef SavedArchivePdf = ({String id, String title, int bytes});

abstract interface class LocalPdfArchiveSource {
  Future<String?> localPath(String key);
}

abstract interface class PdfArchiveStore {
  Future<bool> contains(String key);
  Future<Uint8List?> read(String key);
  Future<void> write(String key, SavedArchivePdf info, Uint8List bytes);
  Future<void> remove(String key);
  Future<List<SavedArchivePdf>> downloads();
}
