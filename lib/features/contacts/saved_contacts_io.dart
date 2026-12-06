import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'saved_contacts_screen.dart';

SavedContactsStore createSavedContactsStore() => _FileContacts();

class _FileContacts implements SavedContactsStore {
  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File(
      '${directory.path}${Platform.pathSeparator}saved-contacts-v1.json',
    );
  }

  @override
  Future<List<SavedContact>> read() async {
    final file = await _file();
    if (!await file.exists()) return [];
    return [
      for (final entry
          in jsonDecode(await file.readAsString()) as List<dynamic>)
        SavedContact.fromJson(entry as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> write(List<SavedContact> contacts) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final staged = File('${file.path}.tmp');
    await staged.writeAsString(
      jsonEncode(contacts.map((contact) => contact.toJson()).toList()),
      flush: true,
    );
    await staged.rename(file.path);
  }
}
