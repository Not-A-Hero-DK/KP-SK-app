import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/book/book_cover_cache.dart';
import 'package:kp_sk_app/features/book/book_cover_store_stub.dart';
import 'package:kp_sk_app/features/book/book_download_policy.dart';
import 'package:kp_sk_app/features/book/book_reading_store.dart';
import 'package:kp_sk_app/features/book/book_screen.dart';
import 'package:kp_sk_app/features/book/book_updates.dart';
import 'package:kp_sk_app/features/book/epub_book.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'support/book_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixture = makeEpubFixture();
  final manifest = Uri.parse('https://books.example.test/manifest.json');

  test('the EPUB parser opens a synthetic two-chapter document', () {
    final edition = EpubBook.read(fixture);
    expect(edition.title, fixtureBookTitle);
    expect(edition.author, 'Fixture Author');
    expect(edition.sections.length, 2);
    expect(
      edition.sections.expand((chapter) => chapter.paragraphs),
      contains(fixtureFirstParagraph),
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
      expect((await updates.download(second)).book.title, fixtureBookTitle);
      expect(await updates.check(2), isNull);

      valid = false;
      final third = (await updates.check(2))!;
      await expectLater(updates.download(third), throwsFormatException);
      final fresh = BookUpdates(manifest, cache: cache, client: client);
      expect((await fresh.loadOffline())?.revision, 2);
      final stored = (await fresh.downloads()).single;
      expect(stored.revision, 2);
      expect(stored.bytes, fixture.lengthInBytes);
      await fresh.removeDownload(stored);
      expect(await fresh.downloads(), isEmpty);
      expect(await fresh.loadOffline(), isNull);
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

  for (final (label, connection, allowed, ask) in [
    (
      'mobile with the default preference',
      BookDownloadConnection.mobile,
      false,
      true,
    ),
    (
      'unknown with the default preference',
      BookDownloadConnection.unknown,
      false,
      true,
    ),
    ('mobile with explicit opt-in', BookDownloadConnection.mobile, true, false),
    (
      'Wi-Fi with the default preference',
      BookDownloadConnection.wifi,
      false,
      false,
    ),
    (
      'offline even with explicit opt-in',
      BookDownloadConnection.offline,
      true,
      false,
    ),
  ]) {
    testWidgets(
      'manual first EPUB download on $label obeys the download policy',
      (tester) async {
        final cache = _MemoryCache();
        var bookRequests = 0;
        final digest = sha256.convert(fixture).toString();
        final client = MockClient((request) async {
          if (request.url == manifest) {
            return http.Response(
              jsonEncode({
                'schema': 1,
                'revision': 1,
                'url': 'revision.epub',
                'bytes': fixture.lengthInBytes,
                'sha256': digest,
              }),
              200,
            );
          }
          bookRequests++;
          return http.Response.bytes(fixture, 200);
        });
        addTearDown(client.close);

        Future<void> waitFor(Finder finder) async {
          for (
            var attempt = 0;
            attempt < 30 && finder.evaluate().isEmpty;
            attempt++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump();
          }
        }

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: const [Locale('en')],
              home: Scaffold(
                body: BookScreen(
                  readingStore: _MemoryReadingStore(),
                  updates: BookUpdates(manifest, cache: cache, client: client),
                  allowMobileDownloads: allowed,
                  checkDownloadConnection: () async => connection,
                ),
              ),
            ),
          );
          await waitFor(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton &&
                  widget.tooltip == 'Refresh archive' &&
                  widget.onPressed != null,
            ),
          );
        });
        expect(find.text('Read offline'), findsNothing);
        expect(bookRequests, 0);
        expect(find.text('Check for updates'), findsNothing);
        final check = find.byTooltip('Refresh archive');
        expect(check, findsOneWidget);
        await tester.ensureVisible(check);
        await tester.runAsync(() async {
          await tester.tap(check);
          await tester.pump();
          await waitFor(find.text('Edition v1 available'));
        });
        await tester.pumpAndSettle();
        final update = find.text('Download');
        final warning = find.text('Download without Wi-Fi?');
        expect(
          bookRequests,
          0,
          reason: 'the manifest does not download the book',
        );
        await tester.ensureVisible(update);

        if (connection == BookDownloadConnection.offline) {
          await tester.tap(update);
          await tester.pumpAndSettle();
          expect(
            find.text('No connection. Get online and try again.'),
            findsOneWidget,
          );
          expect(warning, findsNothing);
          expect(bookRequests, 0);
          return;
        }

        if (ask) {
          await tester.tap(update);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(warning, findsOneWidget);
          expect(
            bookRequests,
            0,
            reason: 'an unanswered prompt cannot start transport',
          );
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(bookRequests, 0);
          expect(await cache.downloads(), isEmpty);
          await tester.tap(update);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            warning,
            findsOneWidget,
            reason: 'cancel does not change Settings',
          );
        }

        await tester.runAsync(() async {
          await tester.tap(ask ? find.text('Download once') : update);
          await tester.pump();
          await waitFor(find.text('Saved for offline reading.'));
        });
        await tester.pumpAndSettle();
        expect(warning, findsNothing);
        expect(bookRequests, 1);
        expect((await cache.downloads()).single.bytes, fixture.lengthInBytes);
        expect(
          (await tester.runAsync(
            () => BookUpdates(manifest, cache: cache).loadOffline(),
          ))?.revision,
          1,
        );
      },
    );
  }

  testWidgets('a normal Book release does not read or present the fixture', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: BookScreen(
              covers: BookCoverCache(store: createBookCoverStore()),
              checkDownloadConnection: () async =>
                  BookDownloadConnection.offline,
            ),
          ),
        ),
      );
      for (
        var attempt = 0;
        attempt < 30 &&
            find.text('2027 · Not yet published').evaluate().isEmpty;
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await tester.pump();
      }
    });
    expect(find.text(fixtureBookTitle), findsNothing);
    expect(
      find.textContaining('not published', findRichText: true),
      findsNothing,
    );
    expect(find.text('2027 · Not yet published'), findsOneWidget);
    expect(find.text('Read offline'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Book archive'), findsNothing);
    final firstBook = find.byKey(
      const ValueKey('catalog-book-kp-2027-kp-book-of-2027'),
    );
    final secondBook = find.byKey(
      const ValueKey('catalog-book-kp-2026-seasons-of-larp'),
    );
    expect(firstBook.hitTestable(), findsOneWidget);
    expect(secondBook.hitTestable(), findsOneWidget);
    expect(tester.getSize(firstBook).width, tester.getSize(secondBook).width);
    expect(tester.getTopLeft(firstBook).dy, tester.getTopLeft(secondBook).dy);
    expect(
      tester.getTopLeft(firstBook).dx,
      lessThan(tester.getTopLeft(secondBook).dx),
    );
    expect(find.byTooltip('Show list view'), findsOneWidget);
    await tester.tap(find.byTooltip('Show list view'));
    await tester.pumpAndSettle();
    expect(tester.getSize(firstBook).height, lessThanOrEqualTo(72));
    expect(tester.getSize(secondBook).height, lessThanOrEqualTo(72));
    expect(tester.getSize(firstBook).width, tester.getSize(secondBook).width);
    expect(
      tester.getTopLeft(firstBook).dy,
      lessThan(tester.getTopLeft(secondBook).dy),
    );
    expect(find.text('2027 · Not yet published'), findsOneWidget);
    await tester.tap(find.byTooltip('Show cover view'));
    await tester.pump();
    expect(tester.getTopLeft(firstBook).dy, tester.getTopLeft(secondBook).dy);
  });

  testWidgets('Book tab opens fixture contents and an offline chapter', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const [Locale('en')],
          home: Scaffold(body: BookScreen(updates: savedFixtureBookUpdates())),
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
    expect(find.text(fixtureBookTitle), findsOneWidget);
    await tester.ensureVisible(find.text('Contents'));
    await tester.tap(find.text('Contents'));
    await tester.pumpAndSettle();
    expect(find.text('Contents & bookmarks'), findsOneWidget);
    final row = find.widgetWithText(ListTile, 'I');
    await tester.scrollUntilVisible(row, 120);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.textContaining(fixtureFirstParagraph), findsOneWidget);
    await tester.tap(find.byTooltip('Bookmark'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Contents'));
    await tester.pumpAndSettle();
    expect(find.text('Bookmarks'), findsOneWidget);
  });

  testWidgets(
    'wide reader keeps its column, back position and saved local progress',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = _MemoryReadingStore();

      Future<void> start() async {
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: const [Locale('en')],
              theme: ConferenceEdition.kp2027.theme(Brightness.dark),
              home: Scaffold(
                body: BookScreen(
                  updates: savedFixtureBookUpdates(),
                  readingStore: store,
                ),
              ),
            ),
          );
          for (
            var attempt = 0;
            attempt < 30 && find.text(fixtureBookTitle).evaluate().isEmpty;
            attempt++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump();
          }
        });
        await tester.pumpAndSettle();
      }

      Future<void> press(Finder button) async {
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await start();
      await press(find.text('Contents'));
      final chapter = find.widgetWithText(ListTile, 'I');
      await tester.scrollUntilVisible(chapter, 120);
      await press(chapter);

      final list = find.byType(ListView);
      final listScroll = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      double offset() =>
          tester.state<ScrollableState>(listScroll).position.pixels;
      expect(tester.getSize(list).width, lessThanOrEqualTo(700));
      final firstParagraph = find.textContaining(fixtureFirstParagraph);
      expect(
        tester.widget<EditableText>(firstParagraph).style.fontFamily,
        'Crimson Pro',
      );
      await press(find.text('Serif / Sans'));
      expect(
        tester.widget<EditableText>(firstParagraph).style.fontFamily,
        'Montserrat',
      );
      await press(find.byTooltip('Bookmark'));

      await tester.drag(list, const Offset(0, -420));
      await tester.pumpAndSettle();
      final beforeContents = offset();
      expect(beforeContents, greaterThan(250));
      expect(
        (store.value?['offsets'] as Map<String, Object?>?)?.values,
        contains(closeTo(beforeContents, 1)),
        reason: 'stored after user scroll',
      );
      await press(find.byTooltip('Contents'));
      expect(find.text('Contents & bookmarks'), findsOneWidget);
      expect(find.text('Bookmarks'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(offset(), closeTo(beforeContents, 1));
      expect(find.byTooltip('Remove bookmark'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Continue reading'), findsOneWidget);
      expect(
        (store.value?['offsets'] as Map<String, Object?>?)?.values,
        contains(closeTo(beforeContents, 1)),
        reason: 'stored before restart',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      await start();
      await press(find.text('Continue reading'));
      expect(offset(), closeTo(beforeContents, 1));
      expect(find.byTooltip('Remove bookmark'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'local fixture server produces a genuine changed EPUB',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final cache = _MemoryCache();
      final port = Platform.environment['KP_TEST_BOOK_PORT'] ?? '8081';
      final updates = BookUpdates(
        Uri.http('127.0.0.1:$port', '/manifest.json'),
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

class _MemoryReadingStore implements BookReadingStore {
  Map<String, Object?>? value;

  @override
  Future<Map<String, Object?>?> read() async => value;

  @override
  Future<void> write(Map<String, Object?> state) async => value = state;
}

class _MemoryCache implements BookPreviewCache {
  (int, String, Uint8List)? _book;

  @override
  Future<(int, String, Uint8List)?> read() async => _book;

  @override
  Future<List<BookDownload>> downloads() async => [
    if (_book case (final revision, final hash, final bytes))
      (revision: revision, sha256Hex: hash, bytes: bytes.length),
  ];

  @override
  Future<void> remove(BookDownload download) async {
    if (_book case (final revision, final hash, _)
        when revision == download.revision && hash == download.sha256Hex) {
      _book = null;
    }
  }

  @override
  Future<void> write(int revision, String sha256Hex, Uint8List bytes) async {
    _book = (revision, sha256Hex, bytes);
  }
}
