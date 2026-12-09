import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'today_announcements.dart';

TodayAnnouncementCache createTodayAnnouncementCache(Uri endpoint) =>
    _FileCache(todayAnnouncementsCacheId(endpoint));

class _FileCache implements TodayAnnouncementCache {
  _FileCache(this.id);

  final String id;
  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File(
      '${directory.path}${Platform.pathSeparator}today-announcements-v1-$id.json',
    );
  }

  @override
  Future<String?> read() async {
    final file = await _file();
    if (!await file.exists()) return null;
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
