import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kp_sk_app/features/book/book_screen.dart';
import 'package:kp_sk_app/features/book/book_updates.dart';
import 'package:kp_sk_app/features/book/epub_book.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List fixture;
  final manifest = Uri.parse('https://books.example.test/manifest.json');

  setUpAll(() async {
    final data = await rootBundle.load('assets/book/preview.epub');
    fixture = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  });

  test('the packaged publisher EPUB opens without a network or cache', () {
    final edition = EpubBook.read(fixture);
    expect(edition.title, 'Pride and Prejudice');
    expect(edition.author, 'Jane Austen');
    expect(edition.sections.length, greaterThan(60));
    expect(
      edition.sections.expand((chapter) => chapter.paragraphs),
      contains(startsWith('It is a truth universally acknowledged')),
    );
  });

  test(
    'reject malformed EPUB downloads rather than replacing offline copy',
    () async {
      final cache = _MemoryCache();
      final digest = sha256.convert(fixture).toString();
      var valid = true;
      final client = MockClient((request) async {
        if (request.url == manifest) {
          return http.Response(
            jsonEncode({
              'schema': 1,
              'revision': valid ? 2 : 3,
              'url': 'revision.epub',
              'bytes': fixture.length,
              'sha256': digest,
            }),
            200,
          );
        }
        return http.Response.bytes(valid ? fixture : [1, 2, 3], 200);
      });
      final updates = BookUpdates(manifest, cache: cache, client: client);
      final second = (await updates.check(1))!;
      expect(second.revision, 2);
      expect(
        (await updates.download(second)).book.title,
        'Pride and Prejudice',
      );
      expect(await updates.check(2), isNull);

      valid = false;
      final third = (await updates.check(2))!;
      await expectLater(updates.download(third), throwsFormatException);
      final fresh = BookUpdates(manifest, cache: cache, client: client);
      expect((await fresh.loadOffline())?.revision, 2);
    },
  );

  test('reject a version file from a different origin', () async {
    final cache = _MemoryCache();
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode({
          'schema': 1,
          'revision': 2,
          'url': 'https://other.example.test/book.epub',
          'bytes': fixture.length,
          'sha256': sha256.convert(fixture).toString(),
        }),
        200,
      ),
    );
    await expectLater(
      BookUpdates(manifest, cache: cache, client: client).check(1),
      throwsFormatException,
    );
    expect(await cache.read(), isNull);
  });

  testWidgets('a normal Book release does not read or present the fixture', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: [Locale('en')],
        home: Scaffold(body: BookScreen(preview: false)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pride and Prejudice'), findsNothing);
    expect(
      find.textContaining('not published', findRichText: true),
      findsNothing,
    );
    expect(find.text('Not yet published'), findsOneWidget);
    expect(find.text('Read offline'), findsNothing);
  });

  testWidgets('Book tab opens fixture contents and an offline chapter', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: [Locale('en')],
          home: Scaffold(body: BookScreen(preview: true)),
        ),
      );
      for (
        var attempt = 0;
        attempt < 30 && find.text('Read offline').evaluate().isEmpty;
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    expect(find.text('Pride and Prejudice'), findsOneWidget);
    await tester.ensureVisible(find.text('Contents'));
    await tester.tap(find.text('Contents'));
    await tester.pumpAndSettle();
    expect(find.text('Contents & bookmarks'), findsOneWidget);
    final row = find.widgetWithText(ListTile, 'I');
    await tester.scrollUntilVisible(row, 120);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('It is a truth universally acknowledged'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Bookmark'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Contents'));
    await tester.pumpAndSettle();
    expect(find.text('Bookmarks'), findsOneWidget);
  });

  test(
    'local fixture server produces a genuine changed EPUB',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final cache = _MemoryCache();
      final updates = BookUpdates(
        Uri.parse('http://127.0.0.1:8081/manifest.json'),
        cache: cache,
      );
      final revision = (await updates.check(1))!;
      final result = await updates.download(revision);
      expect(result.revision, 2);
      expect(
        result.book.sections.expand((chapter) => chapter.paragraphs),
        contains(
          'Offline update verification: this paragraph appears only in test revision 2.',
        ),
      );
      expect((await updates.loadOffline())?.revision, 2);
    }, _RealHttpOverrides()),
    skip: Platform.environment['KP_TEST_BOOK_SERVER'] != '1',
  );
}

class _RealHttpOverrides extends HttpOverrides {}

class _MemoryCache implements BookPreviewCache {
  (int, String, Uint8List)? _book;

  @override
  Future<(int, String, Uint8List)?> read() async => _book;

  @override
  Future<void> write(int revision, String sha256Hex, Uint8List bytes) async {
    _book = (revision, sha256Hex, bytes);
  }
}
