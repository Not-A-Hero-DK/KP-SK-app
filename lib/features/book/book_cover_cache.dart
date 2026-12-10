import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'book_catalog.dart';
import 'book_cover_store.dart';
import 'book_cover_store_stub.dart'
    if (dart.library.io) 'book_cover_store_io.dart';
import 'book_download_policy.dart';

final bookCoverCache = BookCoverCache();

class BookCoverCache {
  BookCoverCache({BookCoverStore? store, this.client})
    : _store = store ?? createBookCoverStore();

  static const _maxBytes = 2 * 1024 * 1024;
  static const _timeout = Duration(seconds: 15);
  final BookCoverStore _store;
  final http.Client? client;
  final _pending = <String, Future<Uint8List?>>{};
  Future<void> _mutations = Future.value();
  int _generation = 0;

  Future<int> usage() async {
    await _mutations;
    return _store.usage();
  }

  Future<void> clear() {
    _generation++;
    _pending.clear();
    return _mutate(_store.clear);
  }

  Future<void> _mutate(Future<void> Function() callback) {
    final next = _mutations.then((_) => callback());
    _mutations = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<Uint8List?> read(
    Uri url, {
    bool allowMobileDownloads = false,
    Future<BookDownloadConnection> Function() checkConnection =
        checkBookDownloadConnection,
  }) {
    if (!isCatalogHttpsUrl(url) || url.port != 443 || url.hasFragment) {
      return Future.value();
    }
    final key = sha256.convert(utf8.encode(url.toString())).toString();
    if (_pending[key] case final existing?) return existing;
    final generation = _generation;
    final result = _read(
      key,
      url,
      generation,
      allowMobileDownloads,
      checkConnection,
    );
    _pending[key] = result;
    return result.whenComplete(() {
      if (identical(_pending[key], result)) _pending.remove(key);
    });
  }

  Future<Uint8List?> _read(
    String key,
    Uri url,
    int generation,
    bool allowMobileDownloads,
    Future<BookDownloadConnection> Function() checkConnection,
  ) async {
    await _mutations;
    try {
      final saved = await _store.read(key);
      if (generation != _generation) return null;
      if (saved != null) return saved;
    } catch (_) {
      // Unavailable storage should not prevent viewing a cover online.
    }
    try {
      final connection = await checkConnection();
      if (generation != _generation ||
          bookDownloadDecision(
                connection,
                allowMobileDownloads: allowMobileDownloads,
                manual: false,
              ) !=
              BookDownloadDecision.allow) {
        return null;
      }
      final bytes = await _fetch(url);
      if (bytes == null || generation != _generation) return null;
      try {
        await _mutate(() async {
          if (generation == _generation) await _store.write(key, bytes);
        });
      } catch (_) {
        // The image can still be displayed if the device cannot cache it.
      }
      return generation == _generation ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _fetch(Uri url) async {
    final httpClient = client ?? http.Client();
    final abort = Completer<void>();
    try {
      return await _readResponse(
        httpClient,
        url,
        abort.future,
      ).timeout(_timeout);
    } finally {
      abort.complete();
      if (client == null) httpClient.close();
    }
  }

  Future<Uint8List?> _readResponse(
    http.Client httpClient,
    Uri url,
    Future<void> abort,
  ) async {
    final request = http.AbortableRequest('GET', url, abortTrigger: abort)
      ..followRedirects = false;
    final response = await httpClient.send(request);
    if (response.statusCode != 200 ||
        (response.contentLength ?? 0) > _maxBytes ||
        !const {'image/jpeg', 'image/png', 'image/webp'}.contains(
          response.headers['content-type']
              ?.split(';')
              .first
              .trim()
              .toLowerCase(),
        )) {
      await response.stream.listen(null).cancel();
      return null;
    }
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (buffer.length + chunk.length > _maxBytes) return null;
      buffer.add(chunk);
    }
    final bytes = buffer.takeBytes();
    if (bytes.isEmpty ||
        (response.contentLength != null &&
            bytes.length != response.contentLength)) {
      return null;
    }
    final imageBuffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    try {
      descriptor = await ui.ImageDescriptor.encoded(imageBuffer);
      if (descriptor.width > 4096 || descriptor.height > 4096) return null;
      final codec = await descriptor.instantiateCodec(
        targetWidth: descriptor.width > 480 ? 480 : descriptor.width,
      );
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
      return bytes;
    } finally {
      descriptor?.dispose();
      imageBuffer.dispose();
    }
  }
}
