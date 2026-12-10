import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'pdf_archive_store_contract.dart';

PdfArchiveStore createPdfArchiveStore() => const _BrowserStore();

class _BrowserStore implements PdfArchiveStore {
  const _BrowserStore();

  Future<web.Cache> _cache() =>
      web.window.caches.open('kp-archive-pdfs-v1').toDart;
  JSString _key(String key) =>
      Uri.base.resolve('/_kp_offline_books/$key.pdf').toString().toJS;

  @override
  Future<bool> contains(String key) async =>
      await (await _cache()).match(_key(key)).toDart != null;

  @override
  Future<Uint8List?> read(String key) async {
    final response = await (await _cache()).match(_key(key)).toDart;
    return response == null
        ? null
        : (await response.arrayBuffer().toDart).toDart.asUint8List();
  }

  @override
  Future<void> write(String key, SavedArchivePdf info, Uint8List bytes) async {
    final headers = web.Headers()
      ..set('x-kp-book-id', info.id)
      ..set('x-kp-book-title', Uri.encodeComponent(info.title))
      ..set('x-kp-book-size', '${info.bytes}');
    final response = web.Response(
      bytes.toJS,
      web.ResponseInit(headers: headers),
    );
    await (await _cache()).put(_key(key), response).toDart;
  }

  @override
  Future<void> remove(String key) async {
    await (await _cache()).delete(_key(key)).toDart;
  }

  @override
  Future<List<SavedArchivePdf>> downloads() async {
    final cache = await _cache();
    final entries = (await cache.keys().toDart).toDart;
    final results = <SavedArchivePdf>[];
    for (final request in entries) {
      final headers = (await cache.match(request).toDart)?.headers;
      final id = headers?.get('x-kp-book-id');
      final title = headers?.get('x-kp-book-title');
      final bytes = int.tryParse(headers?.get('x-kp-book-size') ?? '');
      if (id != null && title != null && bytes != null) {
        results.add((id: id, title: Uri.decodeComponent(title), bytes: bytes));
      }
    }
    return results;
  }
}
