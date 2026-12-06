import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'settings_screen.dart';

AppPreferencesStore createAppPreferencesStore() => _FilePreferences();

class _FilePreferences implements AppPreferencesStore {
  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File(
      '${directory.path}${Platform.pathSeparator}app-preferences-v1.json',
    );
  }

  @override
  Future<AppPreferences> read() async {
    final file = await _file();
    if (!await file.exists()) return const AppPreferences();
    return AppPreferences.fromJson(
      jsonDecode(await file.readAsString()) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> write(AppPreferences preferences) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final staged = File('${file.path}.tmp');
    await staged.writeAsString(jsonEncode(preferences.toJson()), flush: true);
    await staged.rename(file.path);
  }
}
