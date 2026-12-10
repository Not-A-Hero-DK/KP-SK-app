import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'book_pdf_export_stub.dart'
    if (dart.library.io) 'book_pdf_export_io.dart'
    as platform;

bool get canExportBookPdf =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Future<bool> exportBookPdf(String filename, Uint8List pdf) => platform
    .exportBookPdf(filename, pdf, const MethodChannel('kp_sk/book_pdf'));
