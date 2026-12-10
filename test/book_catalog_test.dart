import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kp_sk_app/features/book/book_catalog.dart';
import 'package:kp_sk_app/features/book/book_catalog_cache.dart';
import 'package:kp_sk_app/features/book/book_catalog_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

final _endpoint = Uri.parse('https://catalog.example.test/books.json');
final _source = Uri.parse('https://publisher.example.test/book');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bundled archive is metadata-only and retains distinct editions',
    () async {
      final catalog = BookCatalog.parse(
        await rootBundle.loadString(bookCatalogAsset),
      );
      expect(catalog.entries, hasLength(33));
      expect(catalog.entries.first.year, 2027);
      expect(
        catalog.entries.first.availability,
        BookCatalogAvailability.forthcoming,
      );
      expect(catalog.entries.where((book) => book.year == 2013), hasLength(4));
      expect(
        catalog.entries
            .singleWhere((book) => book.title == 'Exploring Borders')
            .availability,
        BookCatalogAvailability.unavailable,
      );
      expect(
        catalog.entries.every((book) => book.source?.scheme == 'https'),
        isTrue,
      );
    },
  );

  test('rejects duplicate IDs, direct files, and unsafe or missing links', () {
    for (final books in [
      [_entry(), _entry(year: 2027)],
      [_entry(source: 'https://publisher.example.test/book.pdf')],
      [_entry(source: 'https://someone@publisher.example.test/book')],
      [_entry(source: 'file:///path/to/book')],
      [_entry(source: null)],
    ]) {
      expect(() => BookCatalog.parse(_json(1, books)), throwsFormatException);
    }
    expect(() => BookCatalog.parse('<html/>'), throwsFormatException);
  });

  test(
    'only fetches metadata and keeps the last good revision on restart',
    () async {
      final cache = _Cache();
      const bundledRevision = 1;
      var status = 200;
      var body = _json(2, [_entry()]);
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        expect(request.url, _endpoint);
        return http.Response(body, status);
      });
      addTearDown(client.close);
      BookCatalogRepository repo() => BookCatalogRepository(
        loadBundled: () async => _json(bundledRevision, [_entry()]),
        endpoint: _endpoint,
        cache: cache,
        client: client,
      );

      final initial = await repo().initial();
      expect(initial.revision, bundledRevision);
      expect(requested, isEmpty);
      final updated = await repo().refresh(initial);
      expect(updated.revision, 2);
      expect(await repo().initial().then((catalog) => catalog.revision), 2);

      body = _json(1, [_entry()]);
      expect(await repo().refresh(updated), same(updated));
      expect(await repo().initial().then((catalog) => catalog.revision), 2);

      status = 502;
      body = '<html>Unavailable</html>';
      await expectLater(repo().refresh(updated), throwsFormatException);
      status = 200;
      await expectLater(repo().refresh(updated), throwsFormatException);
      expect(await repo().initial().then((catalog) => catalog.revision), 2);
      expect(requested, List.filled(4, _endpoint));

      cache.value = 'invalid cache JSON';
      expect(await repo().initial().then((catalog) => catalog.revision), 1);
    },
  );

  testWidgets('earlier source opens only on tap; future entry stays labeled', (
    tester,
  ) async {
    final opened = <Uri>[];
    final repo = BookCatalogRepository(
      loadBundled: () async => _json(1, [
        _entry(),
        _entry(
          id: 'upcoming',
          title: 'Future conference reader',
          year: 2027,
          source: null,
          availability: 'forthcoming',
        ),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en')],
        home: BookCatalogScreen(
          repository: repo,
          openSource: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2027 · Not yet published'), findsOneWidget);
    expect(opened, isEmpty);
    await tester.tap(find.byKey(const ValueKey('catalog-book-archive')));
    await tester.pumpAndSettle();
    expect(find.textContaining('External source'), findsOneWidget);
    expect(opened, isEmpty);
    expect(find.text('Get Book'), findsNothing);
    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Open source website'),
    );
    await tester.pumpAndSettle();
    expect(opened, [_source]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cover grid has two columns and remembers compact list mode', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final preference = _Cache();
    final repo = BookCatalogRepository(
      loadBundled: () async => _json(1, [
        _entry(id: 'a', title: 'Book A', year: 2026),
        _entry(id: 'b', title: 'Book B', year: 2025),
      ]),
    );
    Widget screen() => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: BookCatalogScreen(repository: repo, viewPreference: preference),
    );
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    final a = find.byKey(const ValueKey('catalog-book-a'));
    final b = find.byKey(const ValueKey('catalog-book-b'));
    expect(tester.getTopLeft(a).dy, tester.getTopLeft(b).dy);
    expect(tester.getTopLeft(a).dx, lessThan(tester.getTopLeft(b).dx));
    await tester.tap(find.byTooltip('Show list view'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(a).dx, tester.getTopLeft(b).dx);
    expect(tester.getTopLeft(a).dy, lessThan(tester.getTopLeft(b).dy));
    expect(tester.getSize(a).height, lessThanOrEqualTo(72));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show cover view'), findsOneWidget);
    await tester.tap(find.byTooltip('Show cover view'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(a).dy, tester.getTopLeft(b).dy);
  });

  test('covers are optional, accept HTTPS and ignore a malformed cover', () {
    final catalog = BookCatalog.parse(
      _json(1, [
        {
          ..._entry(id: 'safe'),
          'coverUrl': 'https://publisher.example/cover.jpg',
        },
        {
          ..._entry(id: 'unsafe'),
          'coverUrl': 'http://publisher.example/cover.jpg',
        },
        _entry(id: 'missing'),
      ]),
    );
    final entries = {for (final entry in catalog.entries) entry.id: entry};
    expect(
      entries['safe']?.coverUrl,
      Uri.parse('https://publisher.example/cover.jpg'),
    );
    expect(entries['unsafe']?.coverUrl, isNull);
    expect(entries['missing']?.coverUrl, isNull);
  });
}

String _json(int revision, List<Map<String, Object?>> books) =>
    jsonEncode({'schema': 1, 'revision': revision, 'books': books});

Map<String, Object?> _entry({
  String id = 'archive',
  String title = 'Archive reader',
  int year = 2020,
  String? source = 'https://publisher.example.test/book',
  String availability = 'source',
}) => {
  'id': id,
  'title': title,
  'year': year,
  'availability': availability,
  'source': ?source,
};

class _Cache implements BookCatalogCache {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}
