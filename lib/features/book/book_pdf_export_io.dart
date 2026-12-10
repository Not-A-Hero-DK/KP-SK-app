import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

Future<bool> exportBookPdf(
  String filename,
  Uint8List pdf,
  MethodChannel channel,
) async {
  final cache = await getTemporaryDirectory();
  final directory = await cache.createTemp('kp-pdf-export-');
  try {
    final file = File.fromUri(
      directory.uri.resolve(Uri.encodeComponent(filename)),
    );
    await file.writeAsBytes(pdf, flush: true);
    return await channel.invokeMethod<bool>('save', file.path) ?? false;
  } finally {
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // The staged copy lives in the app's purgeable cache.
    }
  }
}
