import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'pdf_archive_store_contract.dart';

PdfArchiveStore createPdfArchiveStore() => const _FileStore();

class _FileStore implements PdfArchiveStore, LocalPdfArchiveSource {
  const _FileStore();

  Future<Directory> _folder() async {
    final base = await getApplicationSupportDirectory();
    return Directory.fromUri(base.uri.resolve('kp-archive-pdfs/'));
  }

  File _file(Directory folder, String key, String extension) =>
      File.fromUri(folder.uri.resolve('$key.$extension'));

  @override
  Future<bool> contains(String key) async {
    final folder = await _folder();
    return await _file(folder, key, 'pdf').exists() &&
        await _file(folder, key, 'json').exists();
  }

  @override
  Future<String?> localPath(String key) async {
    if (!await contains(key)) return null;
    return _file(await _folder(), key, 'pdf').path;
  }

  @override
  Future<Uint8List?> read(String key) async {
    if (!await contains(key)) return null;
    return _file(await _folder(), key, 'pdf').readAsBytes();
  }

  @override
  Future<void> write(String key, SavedArchivePdf info, Uint8List bytes) async {
    final folder = await _folder();
    await folder.create(recursive: true);
    final file = _file(folder, key, 'pdf');
    final meta = _file(folder, key, 'json');
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final temp = File('${file.path}.$suffix.tmp');
    final tempMeta = File('${meta.path}.$suffix.tmp');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await tempMeta.writeAsString(
        jsonEncode({'id': info.id, 'title': info.title}),
        flush: true,
      );
      await temp.rename(file.path);
      await tempMeta.rename(meta.path);
    } finally {
      if (await temp.exists()) await temp.delete();
      if (await tempMeta.exists()) await tempMeta.delete();
    }
  }

  @override
  Future<void> remove(String key) async {
    final folder = await _folder();
    for (final extension in ['pdf', 'json']) {
      final file = _file(folder, key, extension);
      if (await file.exists()) await file.delete();
    }
  }

  @override
  Future<List<SavedArchivePdf>> downloads() async {
    final folder = await _folder();
    if (!await folder.exists()) return [];
    final results = <SavedArchivePdf>[];
    final name = RegExp(r'^([a-f0-9]{64})\.json$');
    await for (final entry in folder.list(followLinks: false)) {
      if (entry is! File) continue;
      final key = name.firstMatch(entry.uri.pathSegments.last)?.group(1);
      if (key == null) continue;
      try {
        final file = _file(folder, key, 'pdf');
        if (!await file.exists()) continue;
        final meta = jsonDecode(await entry.readAsString());
        if (meta case {'id': final String id, 'title': final String title}) {
          results.add((id: id, title: title, bytes: await file.length()));
        }
      } on FormatException {
        // Ignore invalid metadata while keeping other downloads available.
      } on FileSystemException {
        // A file can be removed between listing and reading.
      }
    }
    return results;
  }
}
