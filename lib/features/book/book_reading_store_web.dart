import 'dart:convert';

import 'package:web/web.dart' as web;

import 'book_reading_store_contract.dart';

BookReadingStore createBookReadingStore() => const _BrowserReadingStore();

class _BrowserReadingStore implements BookReadingStore {
  const _BrowserReadingStore();

  static const _key = 'kp-sk.test-epub-reading.v1';

  @override
  Future<Map<String, Object?>?> read() async {
    final value = web.window.localStorage.getItem(_key);
    if (value == null || value.length > 32768) return null;
    return jsonDecode(value) as Map<String, Object?>;
  }

  @override
  Future<void> write(Map<String, Object?> state) async {
    web.window.localStorage.setItem(_key, jsonEncode(state));
  }
}
