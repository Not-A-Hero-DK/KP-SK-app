import 'dart:convert';

import 'package:web/web.dart' as web;

import 'saved_activities_store.dart';

SavedActivitiesStore createSavedActivitiesStore() =>
    BrowserSavedActivitiesStore();

class BrowserSavedActivitiesStore implements SavedActivitiesStore {
  static const _key = 'kp-sk.preview-favourites.v1';

  @override
  Future<Set<String>> read() async {
    final value = web.window.localStorage.getItem(_key);
    if (value == null) return {};
    return (jsonDecode(value) as List<dynamic>).cast<String>().toSet();
  }

  @override
  Future<void> write(Set<String> ids) async {
    final storage = web.window.localStorage;
    if (ids.isEmpty) {
      storage.removeItem(_key);
      return;
    }
    storage.setItem(_key, jsonEncode(ids.toList()..sort()));
  }
}
