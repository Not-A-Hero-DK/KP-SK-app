import 'dart:convert';

import 'package:web/web.dart' as web;

import 'settings_screen.dart';

AppPreferencesStore createAppPreferencesStore() => _BrowserPreferences();

class _BrowserPreferences implements AppPreferencesStore {
  static const _key = 'kp-sk.app-preferences.v1';

  @override
  Future<AppPreferences> read() async {
    final value = web.window.localStorage.getItem(_key);
    if (value == null) return const AppPreferences();
    return AppPreferences.fromJson(jsonDecode(value) as Map<String, dynamic>);
  }

  @override
  Future<void> write(AppPreferences preferences) async {
    web.window.localStorage.setItem(_key, jsonEncode(preferences.toJson()));
  }
}
