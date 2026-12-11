import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kp_sk_app/app/conference_page_header.dart';
import 'package:kp_sk_app/features/book/book_catalog.dart';
import 'package:kp_sk_app/features/book/book_catalog_screen.dart';
import 'package:kp_sk_app/features/book/book_cover_cache.dart';
import 'package:kp_sk_app/features/book/book_cover_store_io.dart';
import 'package:kp_sk_app/features/book/book_cover_store_stub.dart' as memory;
import 'package:kp_sk_app/features/book/book_download_policy.dart';
import 'package:kp_sk_app/features/book/offline_downloads_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

final _cover = Uri.parse('https://publisher.example/cover.png');
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNQaPgPAAJjAaB56d6tAAAAAElFTkSuQmCC',
);
Future<BookDownloadConnection> _wifi() async => BookDownloadConnection.wifi;
Future<BookDownloadConnection> _offline() async =>
    BookDownloadConnection.offline;

http.Response _image() =>
    http.Response.bytes(_png, 200, headers: {'content-type': 'image/png'});

Widget _app(Widget child) => MaterialApp(
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: child,
);

class _PendingCoverCache extends BookCoverCache {
  final response = Completer<Uint8List?>();

  @override
  Future<Uint8List?> read(
    Uri url, {
    bool allowMobileDownloads = false,
    Future<BookDownloadConnection> Function() checkConnection =
        checkBookDownloadConnection,
  }) => response.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'cover survives a new cache instance, then clears without touching a PDF',
    () async {
      final folder = await Directory.systemTemp.createTemp('kp-cover-test-');
      addTearDown(() => folder.delete(recursive: true));
      final pdf = await File.fromUri(folder.uri.resolve('downloaded.pdf'))
          .writeAsString('not a cover');
      FileBookCoverStore store() =>
          FileBookCoverStore(directory: () async => folder);
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return _image();
      });
      final first = BookCoverCache(store: store(), client: client);
      final one = first.read(_cover, checkConnection: _wifi);
      final two = first.read(_cover, checkConnection: _wifi);
      expect(await one, _png);
      expect(await two, _png);
      expect(requests, 1);

      final reopened = BookCoverCache(store: store(), client: client);
      expect(await reopened.read(_cover, checkConnection: _offline), _png);
      expect(await reopened.usage(), _png.length);
      final changed = _cover.replace(query: 'revision=2');
      expect(await reopened.read(changed, checkConnection: _offline), isNull);
      expect(requests, 1);
      expect(await reopened.read(changed, checkConnection: _wifi), _png);
      expect(requests, 2);
      expect(await reopened.usage(), 2 * _png.length);

      await reopened.clear();
      expect(await reopened.usage(), 0);
      expect(await reopened.read(_cover, checkConnection: _offline), isNull);
      expect(await pdf.readAsString(), 'not a cover');
    },
  );

  test(
    'clear does not let a pending cover request fill the cache again',
    () async {
      final requested = Completer<void>();
      final response = Completer<http.Response>();
      final cache = BookCoverCache(
        store: memory.createBookCoverStore(),
        client: MockClient((_) {
          requested.complete();
          return response.future;
        }),
      );
      final pending = cache.read(_cover, checkConnection: _wifi);
      await requested.future;
      await cache.clear();
      response.complete(_image());
      expect(await pending, isNull);
      expect(await cache.usage(), 0);
    },
  );

  test('invalid image responses are never saved', () async {
    final cache = BookCoverCache(
      store: memory.createBookCoverStore(),
      client: MockClient(
        (_) async => http.Response(
          '<html>Not an image</html>',
          200,
          headers: {'content-type': 'image/png'},
        ),
      ),
    );
    expect(await cache.read(_cover, checkConnection: _wifi), isNull);
    expect(await cache.usage(), 0);
  });

  for (final reduceMotion in [false, true]) {
    testWidgets('cover skeleton respects reduced motion: $reduceMotion', (
      tester,
    ) async {
      final cache = _PendingCoverCache();
      await tester.pumpWidget(
        _app(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: BookCatalogScreen(
              repository: BookCatalogRepository(
                loadBundled: () async => jsonEncode({
                  'schema': 1,
                  'revision': 1,
                  'books': [
                    {
                      'id': 'cover-test',
                      'year': 2026,
                      'title': 'Cover example',
                      'availability': 'source',
                      'source': 'https://publisher.example/book',
                      'coverUrl': _cover.toString(),
                    },
                  ],
                }),
              ),
              covers: cache,
              checkDownloadConnection: _wifi,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final skeleton = find.byKey(const ValueKey('book-cover-loading'));
      expect(skeleton, findsOneWidget);
      final spinner = find.descendant(
        of: skeleton,
        matching: find.byType(CircularProgressIndicator),
      );
      expect(spinner, findsNothing);
      final animation = find.descendant(
        of: skeleton,
        matching: find.byType(AnimatedBuilder),
      );
      if (reduceMotion) {
        expect(animation, findsNothing);
      } else {
        expect(animation, findsOneWidget);
        final gradient = find.descendant(
          of: animation,
          matching: find.byType(DecoratedBox),
        );
        final before = tester.widget<DecoratedBox>(gradient).decoration;
        await tester.pump(const Duration(milliseconds: 450));
        expect(tester.widget<DecoratedBox>(gradient).decoration, isNot(before));
      }
      cache.response.complete(null);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(skeleton, findsNothing);
      expect(find.text('Cover example'), findsWidgets);
    });
  }

  testWidgets(
    'embedded book header toggles the view and refreshes the catalogue',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const catalog = '{"schema":1,"revision":1,"books":[]}';
      var refreshes = 0;
      await tester.pumpWidget(
        _app(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: BookCatalogScreen(
                embedded: true,
                repository: BookCatalogRepository(
                  loadBundled: () async => catalog,
                  loadRemoteConfig: () async {
                    refreshes++;
                    return catalog;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final header = find.byType(ConferencePageHeader);
      Finder inHeader(IconData icon) =>
          find.descendant(of: header, matching: find.byIcon(icon));
      expect(inHeader(Icons.view_list_outlined), findsOneWidget);
      expect(inHeader(Icons.refresh), findsOneWidget);
      await tester.tap(inHeader(Icons.view_list_outlined));
      await tester.pumpAndSettle();
      expect(inHeader(Icons.grid_view_outlined), findsOneWidget);
      await tester.tap(inHeader(Icons.refresh));
      await tester.pumpAndSettle();
      expect(refreshes, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Offline Downloads lists and clears cover bytes separately', (
    tester,
  ) async {
    final store = memory.createBookCoverStore();
    await store.write('fixture', _png);
    final cache = BookCoverCache(store: store);
    await tester.pumpWidget(_app(OfflineDownloadsScreen(covers: cache)));
    await tester.pumpAndSettle();
    final row = find.widgetWithText(ListTile, 'Cached book covers');
    expect(
      find.descendant(of: row, matching: find.text('${_png.length} B')),
      findsOneWidget,
    );
    final clear = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Clear cover cache',
    );
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await cache.usage(), _png.length);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Clear cover cache'));
    await tester.pumpAndSettle();
    expect(await cache.usage(), 0);
    expect(
      find.descendant(of: row, matching: find.text('0 B')),
      findsOneWidget,
    );
    expect(tester.widget<IconButton>(clear).onPressed, isNull);
  });
}
