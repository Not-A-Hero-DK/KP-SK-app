import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class EpubSection {
  const EpubSection(this.title, this.paragraphs);

  final String title;
  final List<String> paragraphs;
}

/// Minimal offline EPUB reader model for unencrypted, reflowable books.
/// XHTML is parsed into plain text, never evaluated or loaded in a web view.
class EpubBook {
  const EpubBook(this.title, this.author, this.sections);

  static const maxBytes = 8 * 1024 * 1024;
  static const _maxXmlBytes = 4 * 1024 * 1024;

  final String title;
  final String author;
  final List<EpubSection> sections;

  factory EpubBook.read(Uint8List bytes) {
    if (bytes.length > maxBytes) {
      throw const FormatException('The EPUB is too large.');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    if (archive.length > 2000) {
      throw const FormatException('The EPUB has too many entries.');
    }
    var xmlBytes = 0;
    XmlDocument document(String path) {
      final file = archive.findFile(path);
      if (file == null || !file.isFile || file.size < 0) {
        throw const FormatException('A required EPUB file is missing.');
      }
      xmlBytes += file.size;
      if (xmlBytes > _maxXmlBytes) {
        throw const FormatException('The EPUB text is too large.');
      }
      return XmlDocument.parse(utf8.decode(file.content));
    }

    final marker = archive.findFile('mimetype');
    if (marker == null ||
        marker.size != 20 ||
        utf8.decode(marker.content) != 'application/epub+zip') {
      throw const FormatException('Not an EPUB document.');
    }
    final container = document('META-INF/container.xml');
    final rootPath = _elements(
      container,
      'rootfile',
    ).firstOrNull?.getAttribute('full-path');
    if (rootPath == null) {
      throw const FormatException('The EPUB package is missing.');
    }
    final package = document(_resolve('', rootPath));
    final title = _elements(package, 'title').firstOrNull?.innerText.trim();
    final author = _elements(package, 'creator').firstOrNull?.innerText.trim();
    final manifest = <String, (String, String)>{};
    XmlElement? navigation;
    for (final item in _elements(package, 'item')) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      final type = item.getAttribute('media-type');
      if (id == null || href == null || type == null) continue;
      manifest[id] = (href, type);
      if (item.getAttribute('properties')?.split(' ').contains('nav') ??
          false) {
        navigation = item;
      }
    }

    final labels = <String, String>{};
    if (navigation?.getAttribute('href') case final String href) {
      final navPath = _resolve(rootPath, href);
      final doc = document(navPath);
      final toc = _elements(doc, 'nav')
          .where(
            (nav) => nav.attributes.any(
              (attribute) =>
                  attribute.name.local == 'type' &&
                  attribute.value.split(' ').contains('toc'),
            ),
          )
          .firstOrNull;
      if (toc != null) {
        for (final link in _elements(toc, 'a')) {
          final path = link.getAttribute('href');
          final label = _clean(link.innerText);
          if (path == null || label.isEmpty) continue;
          try {
            labels.putIfAbsent(_resolve(navPath, path), () => label);
          } on FormatException {
            // External links are not fetched or shown in the contents.
          }
        }
      }
    }
    final sections = <EpubSection>[];
    for (final ref in _elements(package, 'itemref')) {
      if (ref.getAttribute('linear') == 'no') continue;
      final item = manifest[ref.getAttribute('idref')];
      if (item == null || item.$2 != 'application/xhtml+xml') continue;
      if (sections.length >= 400) {
        throw const FormatException('The EPUB has too many sections.');
      }
      final path = _resolve(rootPath, item.$1);
      final doc = document(path);
      final body = _elements(doc, 'body').firstOrNull;
      if (body == null) continue;
      final title =
          labels[path] ??
          _clean(_elements(doc, 'title').firstOrNull?.innerText ?? '');
      final paragraphs = _paragraphs(body);
      if (paragraphs.isEmpty) continue;
      sections.add(
        EpubSection(
          title.isEmpty ? 'Section ${sections.length + 1}' : title,
          List.unmodifiable(paragraphs),
        ),
      );
    }
    if (sections.isEmpty) {
      throw const FormatException('No readable sections were found.');
    }
    return EpubBook(
      title?.isNotEmpty == true ? title! : 'Untitled book',
      author ?? '',
      List.unmodifiable(sections),
    );
  }

  static Iterable<XmlElement> _elements(XmlNode node, String name) => node
      .descendants
      .whereType<XmlElement>()
      .where((element) => element.name.local == name);

  static String _resolve(String parent, String link) {
    final target = Uri.parse(link);
    if (target.hasScheme ||
        target.hasAuthority ||
        target.path.startsWith('/')) {
      throw const FormatException('EPUB links must stay inside the document.');
    }
    final path = Uri(path: parent).resolveUri(target).path;
    final decoded = Uri.decodeComponent(path);
    if (decoded.isEmpty ||
        decoded.startsWith('/') ||
        decoded.contains(r'\') ||
        decoded.split('/').contains('..')) {
      throw const FormatException('Invalid EPUB link.');
    }
    return decoded;
  }

  static String _clean(String text) =>
      text.replaceAll(RegExp(r'\s+'), ' ').trim();

  static List<String> _paragraphs(XmlElement root) {
    final paragraphs = <String>[];
    const blocks = {'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'pre', 'dt', 'dd'};
    void walk(XmlElement element, int depth) {
      if (depth > 64) {
        throw const FormatException('The EPUB markup is too deep.');
      }
      final tag = element.name.local;
      if (const {'script', 'style', 'svg', 'iframe', 'object'}.contains(tag)) {
        return;
      }
      if (blocks.contains(tag) ||
          ((tag == 'li' || tag == 'blockquote') &&
              !element.descendants.whereType<XmlElement>().any(
                (child) => blocks.contains(child.name.local),
              ))) {
        final text = _clean(element.innerText);
        if (text.isNotEmpty) paragraphs.add(text);
        return;
      }
      for (final child in element.childElements) {
        walk(child, depth + 1);
      }
    }

    walk(root, 0);
    return paragraphs;
  }
}
