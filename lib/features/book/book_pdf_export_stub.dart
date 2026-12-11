import 'package:flutter/services.dart';

Future<bool> exportBookPdf(
  String filename,
  Uint8List pdf,
  MethodChannel channel,
) => Future.value(false);
