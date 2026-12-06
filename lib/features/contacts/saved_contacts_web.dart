import 'dart:convert';

import 'package:web/web.dart' as web;

import 'saved_contacts_screen.dart';

SavedContactsStore createSavedContactsStore() => _BrowserContacts();

class _BrowserContacts implements SavedContactsStore {
  static const _key = 'kp-sk.saved-contacts.v1';

  @override
  Future<List<SavedContact>> read() async {
    final value = web.window.localStorage.getItem(_key);
    if (value == null) return [];
    return [
      for (final entry in jsonDecode(value) as List<dynamic>)
        SavedContact.fromJson(entry as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> write(List<SavedContact> contacts) async {
    web.window.localStorage.setItem(
      _key,
      jsonEncode(contacts.map((contact) => contact.toJson()).toList()),
    );
  }
}
