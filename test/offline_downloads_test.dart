import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/book/book_updates.dart';
import 'package:kp_sk_app/features/book/offline_downloads_screen.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/venue/venue_maps_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('lists actual file size and removes only after confirmation', (
    tester,
  ) async {
    final cache = _DownloadCache();
    final updates = BookUpdates(null, cache: cache);
    var removed = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: OfflineDownloadsScreen(
          updates: updates,
          onRemoved: () => removed++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('v3 · 1.5 kB'), findsOneWidget);
    final remove = find.byTooltip('Remove download');
    final confirm = find.widgetWithText(FilledButton, 'Remove download');
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(removed, 0);
    expect(cache.present, isTrue);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(removed, 1);
    expect(cache.present, isFalse);
    expect(find.text('No downloaded files yet.'), findsOneWidget);
    expect(find.textContaining('Total book file size: 0 B.'), findsOneWidget);
    expect(remove, findsNothing);
  });
  testWidgets('only a persisted program snapshot is listed as offline', (
    tester,
  ) async {
    DateTime? cached;
    final programme = ProgrammeController(
      const [],
      _ActivityStore(),
      const {},
      cacheTimestamp: () => cached,
      publicationStatus: () => false,
      refreshProgramme: () async => const [],
    );
    addTearDown(programme.dispose);
    await tester.pumpWidget(
      _app(
        OfflineDownloadsScreen(programme: programme),
        floors: {VenueFloor.ground},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Not saved for offline use.'), findsOneWidget);
    expect(
      find.text('Some floor plans are included for offline use.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('The sports center and hotel floor plans'),
      findsNothing,
    );
    expect(find.textContaining('Total book file size: 0 B.'), findsOneWidget);

    await programme.refresh();
    await tester.pumpAndSettle();
    expect(programme.lastOnlineRefreshAt, isNotNull);
    expect(find.text('Not saved for offline use.'), findsOneWidget);
    expect(find.textContaining('Program last saved:'), findsNothing);

    cached = DateTime.utc(2027, 3, 5, 12);
    await programme.refresh();
    await tester.pumpAndSettle();
    expect(find.textContaining('Program last saved:'), findsOneWidget);
    expect(
      find.text('The schedule has not been published yet.'),
      findsOneWidget,
    );
    expect(find.text('Not saved for offline use.'), findsNothing);
  });

  testWidgets('narrow offline summary totals both separate saved downloads', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 900));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final cache = _DownloadCache(withSecondFile: true);
    await tester.pumpWidget(
      _app(
        OfflineDownloadsScreen(updates: BookUpdates(null, cache: cache)),
        floors: VenueFloor.floorPlans.toSet(),
        dark: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Offline status'), findsOneWidget);
    expect(
      find.text('The sports center and hotel floor plans work offline.'),
      findsOneWidget,
    );
    final total = find.textContaining('Total book file size: 3.5 kB.');
    await tester.scrollUntilVisible(total, 120);
    expect(total, findsOneWidget);
    expect(
      find.textContaining('Books bundled with the app are not counted.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

Widget _app(
  OfflineDownloadsScreen home, {
  required Set<VenueFloor> floors,
  bool dark = false,
}) => DefaultAssetBundle(
  bundle: _VenueAssets(floors),
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: dark ? ThemeData.dark() : ThemeData.light(),
    home: home,
  ),
);

class _VenueAssets extends CachingAssetBundle {
  _VenueAssets(this.floors);
  final Set<VenueFloor> floors;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        for (final floor in floors)
          floor.asset: [
            {'asset': floor.asset},
          ],
      })!;
    }
    return rootBundle.load(key);
  }
}

class _ActivityStore implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => const {};

  @override
  Future<void> write(Set<String> ids) async {}
}

class _DownloadCache implements BookPreviewCache {
  _DownloadCache({this.withSecondFile = false});

  final bool withSecondFile;
  final BookDownload file = (
    revision: 3,
    sha256Hex: 'test digest',
    bytes: 1500,
  );
  bool present = true;

  @override
  Future<List<BookDownload>> downloads() async => [
    if (present) file,
    if (withSecondFile) (revision: 2, sha256Hex: 'test digest 2', bytes: 2000),
  ];

  @override
  Future<void> remove(BookDownload download) async {
    expect(download, file);
    present = false;
  }

  @override
  Future<(int, String, Uint8List)?> read() async => null;

  @override
  Future<void> write(int revision, String sha256Hex, Uint8List bytes) async {
    throw UnsupportedError('This test exercises an already saved file.');
  }
}
