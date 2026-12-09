import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'book_updates.dart';
import 'epub_book.dart';

BookPreviewCache createBookPreviewCache(String namespace) =>
    _NativeCache(namespace);

class _NativeCache implements BookPreviewCache {
  const _NativeCache(this.namespace);

  final String namespace;
  static final _nameFormat = RegExp(r'^([0-9]{1,10})-([a-f0-9]{64})\.epub$');

  Future<Directory> _folder() async {
    final base = await getApplicationSupportDirectory();
    return Directory.fromUri(base.uri.resolve('kp-test-book-$namespace/'));
  }

  @override
  Future<(int, String, Uint8List)?> read() async {
    final folder = await _folder();
    if (!await folder.exists()) return null;
    final entries = await _saved(folder);
    for (final (revision, digest, file) in entries) {
      if (await file.length() > EpubBook.maxBytes) continue;
      return (revision, digest, await file.readAsBytes());
    }
    return null;
  }

  @override
  Future<List<BookDownload>> downloads() async {
    final folder = await _folder();
    if (!await folder.exists()) return [];
    return [
      for (final (revision, digest, file) in await _saved(folder))
        (revision: revision, sha256Hex: digest, bytes: await file.length()),
    ];
  }

  @override
  Future<void> remove(BookDownload download) async {
    final folder = await _folder();
    if (!await folder.exists()) return;
    for (final (revision, digest, file) in await _saved(folder)) {
      if (revision == download.revision && digest == download.sha256Hex) {
        await file.delete();
        return;
      }
    }
  }

  Future<List<(int, String, File)>> _saved(Directory folder) async {
    final files = <(int, String, File)>[];
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is! File) continue;
      final parts = _nameFormat.firstMatch(entity.uri.pathSegments.last);
      if (parts == null) continue;
      files.add((int.parse(parts[1]!), parts[2]!, entity));
    }
    files.sort((a, b) => b.$1.compareTo(a.$1));
    return files;
  }

  @override
  Future<void> write(int revision, String sha256Hex, Uint8List bytes) async {
    final folder = await _folder();
    await folder.create(recursive: true);
    final finalFile = File.fromUri(
      folder.uri.resolve('$revision-$sha256Hex.epub'),
    );
    if (await finalFile.exists()) return;
    final temp = File.fromUri(
      folder.uri.resolve(
        'download-${DateTime.now().microsecondsSinceEpoch}.tmp',
      ),
    );
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(finalFile.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
    // A previous file must not be deleted before the replacement is safely in
    // place. Cleanup failure never invalidates the completed download.
    try {
      for (final entry in (await _saved(folder)).skip(2)) {
        await entry.$3.delete();
      }
    } on FileSystemException {
      // Keep old local entries if cleanup is unavailable.
    }
  }
}
