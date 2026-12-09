import 'dart:convert';

import 'package:web/web.dart' as web;

import 'contact_draft.dart';

ContactDraftStore createContactDraftStore() => _BrowserContactDraft();

class _BrowserContactDraft implements ContactDraftStore {
  static const _key = 'kp-sk.contact-draft.v1';

  @override
  Future<ContactDraft> read() async {
    final raw = web.window.localStorage.getItem(_key);
    return raw == null
        ? ContactDraft()
        : ContactDraft.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  @override
  Future<void> write(ContactDraft value) async {
    web.window.localStorage.setItem(_key, jsonEncode(value.toJson()));
  }
}
