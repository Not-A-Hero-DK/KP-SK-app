import 'package:web/web.dart' as web;

import 'today_announcements.dart';

TodayAnnouncementCache createTodayAnnouncementCache(Uri endpoint) =>
    _BrowserCache(todayAnnouncementsCacheId(endpoint));

class _BrowserCache implements TodayAnnouncementCache {
  _BrowserCache(String id) : _key = 'kp-sk.today-announcements.v1.$id';

  final String _key;

  @override
  Future<String?> read() async => web.window.localStorage.getItem(_key);

  @override
  Future<void> write(String value) async =>
      web.window.localStorage.setItem(_key, value);
}
