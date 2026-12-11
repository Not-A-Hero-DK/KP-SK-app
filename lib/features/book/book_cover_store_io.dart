import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'book_cover_store.dart';

BookCoverStore createBookCoverStore() => FileBookCoverStore();

class FileBookCoverStore implements BookCoverStore {
  FileBookCoverStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getTemporaryDirectory;

  static const _entryLimit = 64;
  static const _fileLimit = 2 * 1024 * 1024;
  static const _totalLimit = 24 * 1024 * 1024;
  static final _filename = RegExp(r'^[a-f0-9]{64}\.cover$');
  final Future<Directory> Function() _directory;

  Future<Directory> _folder() async =>
      Directory.fromUri((await _directory()).uri.resolve('kp-book-covers-v1/'));

  File _file(Directory folder, String key) {
    final name = '$key.cover';
    if (!_filename.hasMatch(name)) throw ArgumentError('Invalid cover key.');
    return File.fromUri(folder.uri.resolve(name));
  }

  @override
  Future<Uint8List?> read(String key) async {
    final file = _file(await _folder(), key);
    if (!await file.exists()) return null;
    final size = await file.length();
    return size > 0 && size <= _fileLimit ? file.readAsBytes() : null;
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    if (bytes.length > _fileLimit) return;
    final folder = await _folder();
    final file = _file(folder, key);
    await folder.create(recursive: true);
    final staged = File('${file.path}.part');
    try {
      await staged.writeAsBytes(bytes, flush: true);
      await staged.rename(file.path);
    } finally {
      if (await staged.exists()) await staged.delete();
    }
    final entries = await _entries();
    entries.sort((a, b) {
      if (a.$1.path == file.path) return -1;
      if (b.$1.path == file.path) return 1;
      return b.$2.modified.compareTo(a.$2.modified);
    });
    var total = 0;
    for (final (index, (entry, stat)) in entries.indexed) {
      total += stat.size;
      if (index >= _entryLimit || total > _totalLimit) await entry.delete();
    }
  }

  Future<List<(File, FileStat)>> _entries() async {
    final folder = await _folder();
    if (!await folder.exists()) return [];
    final entries = <(File, FileStat)>[];
    await for (final file in folder.list(followLinks: false)) {
      if (file is File && _filename.hasMatch(file.uri.pathSegments.last)) {
        final stat = await file.stat();
        if (stat.type == FileSystemEntityType.file) entries.add((file, stat));
      }
    }
    return entries;
  }

  @override
  Future<int> usage() async =>
      (await _entries()).fold<int>(0, (total, item) => total + item.$2.size);

  @override
  Future<void> clear() async {
    for (final (file, _) in await _entries()) {
      if (await file.exists()) await file.delete();
    }
  }
}
