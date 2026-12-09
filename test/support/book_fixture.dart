import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:kp_sk_app/features/book/book_updates.dart';

const fixtureBookTitle = 'Reader fixture';
const fixtureFirstParagraph = 'Offline reader fixture paragraph one.';

Uint8List makeEpubFixture() {
  final paragraphs = List.generate(
    100,
    (index) => '<p>Offline chapter paragraph ${index + 2}.</p>',
  ).join();
  final files = {
    'mimetype': 'application/epub+zip',
    'META-INF/container.xml':
        '<container><rootfiles>'
        '<rootfile full-path="package.opf"/></rootfiles></container>',
    'package.opf':
        '<package xmlns:dc="http://purl.org/dc/elements/1.1/">'
        '<metadata><dc:title>$fixtureBookTitle</dc:title>'
        '<dc:creator>Fixture Author</dc:creator></metadata><manifest>'
        '<item id="one" href="one.xhtml" media-type="application/xhtml+xml"/>'
        '<item id="two" href="two.xhtml" media-type="application/xhtml+xml"/>'
        '</manifest><spine><itemref idref="one"/><itemref idref="two"/>'
        '</spine></package>',
    'one.xhtml':
        '<html><head><title>I</title></head>'
        '<body><p>$fixtureFirstParagraph</p>$paragraphs</body></html>',
    'two.xhtml':
        '<html><head><title>II</title></head>'
        '<body><p>Second chapter.</p></body></html>',
  };
  final archive = Archive();
  for (final entry in files.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

BookUpdates savedFixtureBookUpdates() {
  final fixture = makeEpubFixture();
  return BookUpdates(
    null,
    cache: _SavedFixtureCache(fixture, sha256.convert(fixture).toString()),
  );
}

class _SavedFixtureCache implements BookPreviewCache {
  _SavedFixtureCache(this.bytes, this.digest);

  final Uint8List bytes;
  final String digest;

  @override
  Future<(int, String, Uint8List)?> read() async => (1, digest, bytes);

  @override
  Future<List<BookDownload>> downloads() async => [
    (revision: 1, sha256Hex: digest, bytes: bytes.length),
  ];

  @override
  Future<void> write(int revision, String sha256Hex, Uint8List bytes) =>
      throw UnsupportedError('Read-only test fixture');

  @override
  Future<void> remove(BookDownload download) =>
      throw UnsupportedError('Read-only test fixture');
}
