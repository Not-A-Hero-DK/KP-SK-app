import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'book_catalog.dart';
import 'pdf_archive_store.dart';
import 'pdf_archive_store_contract.dart';

export 'pdf_archive_store_contract.dart' show SavedArchivePdf;

class ArchivePdfDownloads {
  ArchivePdfDownloads({PdfArchiveStore? store, this.client})
    : _store = store ?? createPdfArchiveStore();

  final PdfArchiveStore _store;
  final http.Client? client;
  static const maxBytes = 64 * 1024 * 1024;
  static const _timeout = Duration(seconds: 45);

  String _key(String id) => sha256.convert(utf8.encode(id)).toString();
  Future<bool> contains(String id) => _store.contains(_key(id));
  Future<Uint8List?> read(String id) => _store.read(_key(id));
  Future<String?> localPath(String id) async {
    final store = _store;
    return store is LocalPdfArchiveSource
        ? (store as LocalPdfArchiveSource).localPath(_key(id))
        : null;
  }

  Future<void> remove(String id) => _store.remove(_key(id));
  Future<List<SavedArchivePdf>> downloads() => _store.downloads();

  Future<Uint8List> download(
    BookCatalogEntry book, {
    bool keepInApp = true,
    Future<void>? abortTrigger,
    void Function(int received, int? total)? onProgress,
    void Function()? onSaving,
  }) async {
    final url = book.pdf;
    if (!isCatalogPdfUrl(url)) throw const FormatException('Invalid PDF URL.');
    var cancelled = false;
    unawaited(abortTrigger?.then((_) => cancelled = true));
    final connection = client ?? http.Client();
    try {
      final result = await _download(
        connection,
        url!,
        abortTrigger,
        onProgress,
      ).timeout(_timeout);
      if (cancelled) throw http.RequestAbortedException(url);
      onSaving?.call();
      if (keepInApp) {
        await _store.write(_key(book.id), (
          id: book.id,
          title: book.title,
          bytes: result.length,
        ), result);
      }
      return result;
    } finally {
      if (client == null) connection.close();
    }
  }

  Future<Uint8List> _download(
    http.Client client,
    Uri url,
    Future<void>? abortTrigger,
    void Function(int, int?)? onProgress,
  ) async {
    final request = http.AbortableRequest(
      'GET',
      url,
      abortTrigger: abortTrigger,
    )..followRedirects = false;
    request.headers['Accept'] = 'application/pdf';
    final response = await client.send(request);
    if (response.statusCode != 200 ||
        (response.contentLength ?? 0) > maxBytes) {
      await response.stream.listen(null).cancel();
      throw const FormatException('Invalid PDF response.');
    }
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (buffer.length + chunk.length > maxBytes) {
        throw const FormatException('PDF exceeds download size limit.');
      }
      buffer.add(chunk);
      onProgress?.call(buffer.length, response.contentLength);
    }
    final pdf = buffer.takeBytes();
    if (pdf.length < 10 ||
        (response.contentLength != null &&
            pdf.length != response.contentLength) ||
        ascii.decode(pdf.take(5).toList(), allowInvalid: true) != '%PDF-' ||
        !latin1
            .decode(pdf.sublist(pdf.length > 1024 ? pdf.length - 1024 : 0))
            .trimRight()
            .endsWith('%%EOF')) {
      throw const FormatException('Expected a complete PDF.');
    }
    return pdf;
  }
}
