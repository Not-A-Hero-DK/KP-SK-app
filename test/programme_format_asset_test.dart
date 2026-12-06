import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  testWidgets('the Miscellaneous asset contains only the three sparkles', (
    tester,
  ) async {
    final svg = XmlDocument.parse(
      await rootBundle.loadString('assets/programme/miscellaneous.svg'),
    );
    expect(svg.findAllElements('path'), hasLength(3));
    expect(svg.findAllElements('circle'), isEmpty);
    expect(svg.findAllElements('ellipse'), isEmpty);
  });
}
