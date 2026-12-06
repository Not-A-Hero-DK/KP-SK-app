import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool downloadCalendarFile(String value) {
  final url = web.URL.createObjectURL(
    web.Blob(
      [value.toJS].toJS,
      web.BlobPropertyBag(type: 'text/calendar;charset=utf-8'),
    ),
  );
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = 'knudepunkt-programme.ics';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  // Give the browser time to consume the URL.
  Future<void>.delayed(const Duration(seconds: 5), () {
    web.URL.revokeObjectURL(url);
  });
  return true;
}
