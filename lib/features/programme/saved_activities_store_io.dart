import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'saved_activities_store.dart';

SavedActivitiesStore createSavedActivitiesStore() => FileSavedActivitiesStore();

class FileSavedActivitiesStore implements SavedActivitiesStore {
  FileSavedActivitiesStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _file() async {
    final directory = await _directory();
    return File(
      '${directory.path}${Platform.pathSeparator}preview-favourites.json',
    );
  }

  @override
  Future<Set<String>> read() async {
    final file = await _file();
    if (!await file.exists()) return {};
    final entries = jsonDecode(await file.readAsString()) as List<dynamic>;
    return entries.cast<String>().toSet();
  }

  @override
  Future<void> write(Set<String> ids) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final staged = File('${file.path}.tmp');
    await staged.writeAsString(jsonEncode(ids.toList()..sort()), flush: true);
    await staged.rename(file.path);
  }
}
