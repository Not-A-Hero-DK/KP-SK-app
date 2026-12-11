import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/venue/venue_maps_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

final _sampleImage = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLttAAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an unapproved preview is hidden when previews are disabled', () async {
    final bundle = _VenueBundle({}, previews: VenueFloor.floorPlans.toSet());
    expect(await bundledVenueFloors(bundle, allowPreview: false), isEmpty);
    expect(await bundledVenueFloors(bundle), VenueFloor.floorPlans.toSet());
    expect(
      await loadBundledFloor(bundle, VenueFloor.basement, allowPreview: false),
      isNull,
    );
    expect(await loadBundledFloor(bundle, VenueFloor.basement), _sampleImage);
  });

  test(
    'the packaged venue and hotel floors load without debug previews',
    () async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final venueMaps = manifest
          .listAssets()
          .where(
            (key) => key.startsWith('assets/venue/') && key.endsWith('.webp'),
          )
          .toSet();
      expect(
        venueMaps,
        VenueFloor.floorPlans.map((floor) => floor.asset).toSet(),
      );
      expect(
        await bundledVenueFloors(rootBundle, allowPreview: false),
        VenueFloor.floorPlans.toSet(),
      );
      for (final floor in VenueFloor.floorPlans) {
        final bytes = await loadBundledFloor(
          rootBundle,
          floor,
          allowPreview: false,
        );
        expect(bytes, isNotNull);
        final codec = await ui.instantiateImageCodec(bytes!);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, greaterThan(1000));
        expect(frame.image.height, greaterThan(1000));
        frame.image.dispose();
        codec.dispose();
      }
    },
  );

  testWidgets('all floor plans open without an offline badge or Area Map', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final opened = <Uri>[];
    final requested = <VenueFloor>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: VenueMapsScreen(
          openLink: (uri) async {
            opened.add(uri);
            return true;
          },
          loadFloor: (floor) async {
            requested.add(floor);
            return _sampleImage;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    void expectNoAreaMapOrBadge() {
      expect(find.byKey(const Key('venue-area-action')), findsNothing);
      expect(find.text('Area map'), findsNothing);
      expect(find.text('Satellite'), findsNothing);
      expect(
        find.textContaining('Offline map', findRichText: true),
        findsNothing,
      );
      expect(find.byIcon(Icons.offline_pin_outlined), findsNothing);
    }

    expect(find.byType(InteractiveViewer).hitTestable(), findsOneWidget);
    expectNoAreaMapOrBadge();
    for (final (selector, label) in [
      ('basement', 'Basement'),
      ('hotel', 'Sportshotel Vejen · Ground floor'),
      ('hotelFirst', 'Sportshotel Vejen · First floor'),
    ]) {
      final tile = find.byKey(Key('venue-map-$selector'));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(tester.widget<Image>(find.byType(Image)).semanticLabel, label);
      expectNoAreaMapOrBadge();
    }
    expect(requested, [
      VenueFloor.ground,
      VenueFloor.basement,
      VenueFloor.hotelGround,
      VenueFloor.hotelFirst,
    ]);
    expect(opened, isEmpty);

    final directions = find.text('Walking directions');
    await tester.ensureVisible(directions);
    await tester.tap(directions);
    await tester.pumpAndSettle();
    expect(opened.single.path, '/maps/dir/');
    expect(
      opened.single.queryParameters['destination'],
      'Sportshotel Vejen, Jacob Gades Allé 1, 6600 Vejen',
    );

    final hostel = find.byKey(const Key('venue-map-hostel'));
    await tester.ensureVisible(hostel);
    await tester.tap(hostel);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.text('Danhostel Vejen Sport'), findsOneWidget);
    expectNoAreaMapOrBadge();
    expect(requested, hasLength(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('map choices use program-style selection without checkmarks', (
    tester,
  ) async {
    // Use real glyph widths rather than Flutter's fixed-width Ahem test font.
    await tester.runAsync(() async {
      final font = FontLoader(StitchType.textFamily)
        ..addFont(rootBundle.load('assets/fonts/Montserrat.ttf'));
      await font.load();
    });
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ConferenceEdition.kp2027.theme(Brightness.light),
        home: VenueMapsScreen(loadFloor: (_) async => _sampleImage),
      ),
    );
    await tester.pumpAndSettle();

    final mainVenue = find.byKey(const Key('venue-map-mainVenue'));
    expect(mainVenue.hitTestable(), findsOneWidget);
    expect(find.byType(InteractiveViewer).hitTestable(), findsOneWidget);
    final ground = find.byKey(const Key('venue-map-ground'));
    final basement = find.byKey(const Key('venue-map-basement'));
    final hotel = find.byKey(const Key('venue-map-hotel'));
    final hostel = find.byKey(const Key('venue-map-hostel'));
    bool? selected(Finder tab) =>
        tester.widget<Semantics>(tab).properties.selected;
    TextDecoration? decoration(Finder tab) => tester
        .widget<Text>(find.descendant(of: tab, matching: find.byType(Text)))
        .style
        ?.decoration;

    expect(ground, findsOneWidget);
    expect(basement, findsOneWidget);
    expect(hotel, findsOneWidget);
    expect(hostel, findsOneWidget);
    expect(selected(ground), isTrue);
    expect(selected(basement), isFalse);
    expect(selected(hostel), isFalse);
    expect(decoration(ground), TextDecoration.underline);
    expect(decoration(basement), TextDecoration.none);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);
    expect(selected(hotel), isFalse);
    expect(tester.getTopLeft(ground).dy, tester.getTopLeft(basement).dy);
    expect(selected(mainVenue), isTrue);
    final widths = [
      for (final tab in [ground, basement]) tester.getSize(tab).width,
    ];

    await tester.ensureVisible(basement);
    await tester.pumpAndSettle();
    await tester.tap(basement);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(ground).dy, tester.getTopLeft(basement).dy);
    expect(selected(ground), isFalse);
    expect(selected(basement), isTrue);
    expect(decoration(ground), TextDecoration.none);
    expect(decoration(basement), TextDecoration.underline);
    expect([
      for (final tab in [ground, basement]) tester.getSize(tab).width,
    ], widths);
  });

  testWidgets('map choices stack without clipping at 320 dp and 200% text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: VenueMapsScreen(loadFloor: (_) async => _sampleImage),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('venue-map-hostel')),
      250,
    );
    await tester.pumpAndSettle();
    final choices = [
      for (final name in ['mainVenue', 'hotel', 'hostel'])
        tester.getRect(find.byKey(ValueKey('venue-map-$name'))),
    ];
    expect(choices[1].top - choices[0].bottom, 8);
    expect(choices[2].top - choices[1].bottom, 8);
    for (final choice in choices) {
      expect(choice.width, 288);
      expect(choice.height, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a partial map bundle can still show its valid floor', (
    tester,
  ) async {
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: _VenueBundle({VenueFloor.ground}),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: VenueMapsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(InteractiveViewer), 240);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('viewer opens, switches and labels two bundled test maps', (
    tester,
  ) async {
    final bundle = _VenueBundle({}, previews: VenueFloor.floorPlans.toSet());
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: bundle,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: VenueMapsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Venue & room maps'), findsOneWidget);
    await tester.scrollUntilVisible(find.byType(InteractiveViewer), 240);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final zoom = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    await tester.ensureVisible(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zoom in'));
    expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
    final basement = find.byKey(const Key('venue-map-basement'));
    await tester.dragFrom(
      tester.getTopLeft(find.byType(ListView)) + const Offset(8, 160),
      const Offset(0, 650),
    );
    await tester.pumpAndSettle();
    await tester.tap(basement);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(zoom.value.getMaxScaleOnAxis(), 1);
    expect(tester.widget<Image>(find.byType(Image)).semanticLabel, 'Basement');
    expect(find.textContaining('testing only'), findsNothing);
    expect(find.textContaining('Official floor plan'), findsNothing);
    expect(
      find.textContaining('internet required', findRichText: true),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'map pinches in preview and opens a rotatable full-screen view on tap',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: VenueMapsScreen(loadFloor: (_) async => _sampleImage),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open full screen'), findsNothing);
      final viewer = find.byType(InteractiveViewer);
      await tester.scrollUntilVisible(viewer, 240);
      await tester.ensureVisible(viewer);
      await tester.pumpAndSettle();
      final previewZoom = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      await _pinchOpen(tester, viewer);
      expect(previewZoom.value.getMaxScaleOnAxis(), greaterThan(1));
      expect(find.text('Venue & room maps'), findsOneWidget);
      await tester.tap(viewer);
      await tester.pumpAndSettle();
      expect(
        tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns,
        1,
      );
      final zoom = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      expect(tester.getSize(viewer).width, 390);
      await _pinchOpen(tester, viewer);
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
      await tester.tap(find.byTooltip('Rotate map'));
      await tester.pumpAndSettle();
      expect(zoom.value.getMaxScaleOnAxis(), 1);
      expect(
        tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns,
        2,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Venue & room maps'), findsOneWidget);
      expect(find.text('Open full screen'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('wide map is centered and retains working zoom controls', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: VenueMapsScreen(loadFloor: (_) async => _sampleImage),
      ),
    );
    await tester.pumpAndSettle();
    final map = find.byType(InteractiveViewer);
    expect(tester.getSize(map).width, lessThan(740));
    expect(tester.getCenter(map).dx, 720);
    expect(find.textContaining('controls to zoom'), findsOneWidget);
    final zoomIn = find.byTooltip('Zoom in');
    await tester.ensureVisible(zoomIn);
    await tester.pumpAndSettle();
    final zoomOut = find.byTooltip('Zoom out');
    final reset = find.byTooltip('Reset zoom');
    final mapBottom = tester.getRect(map).bottom;
    for (final control in [zoomIn, zoomOut, reset]) {
      expect(tester.getRect(control).top, greaterThanOrEqualTo(mapBottom));
    }
    final zoom = tester
        .widget<InteractiveViewer>(map)
        .transformationController!;
    await tester.tap(zoomIn);
    await tester.tap(zoomIn);
    final zoomed = zoom.value.getMaxScaleOnAxis();
    expect(zoomed, greaterThan(1));
    await tester.tap(zoomOut);
    expect(zoom.value.getMaxScaleOnAxis(), lessThan(zoomed));
    await tester.tap(reset);
    expect(zoom.value.getMaxScaleOnAxis(), 1);
    expect(tester.takeException(), isNull);
  });

  test(
    'venue maps load from the app bundle, without calling a server',
    () async {
      final bundle = _VenueBundle({VenueFloor.ground});
      expect(await bundledVenueFloors(bundle), {VenueFloor.ground});
      expect(await loadBundledFloor(bundle, VenueFloor.basement), isNull);
      expect(await loadBundledFloor(bundle, VenueFloor.ground), _sampleImage);
    },
  );

  testWidgets(
    'venue viewer opens its bundled floor and clearly handles a missing floor',
    (tester) async {
      final bundle = _VenueBundle({VenueFloor.ground});
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: bundle,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: VenueMapsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byType(InteractiveViewer), 240);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final zoom = tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
      await tester.ensureVisible(find.byTooltip('Zoom in'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Zoom in'));
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
      final basement = find.byKey(const Key('venue-map-basement'));
      await tester.dragFrom(
        tester.getTopLeft(find.byType(ListView)) + const Offset(8, 160),
        const Offset(0, 650),
      );
      await tester.pumpAndSettle();
      await tester.tap(basement);
      await tester.pumpAndSettle();
      expect(
        find.text('This floor plan is not included in this build.'),
        findsOneWidget,
      );
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _pinchOpen(WidgetTester tester, Finder viewer) async {
  final center = tester.getCenter(viewer);
  final first = await tester.startGesture(
    center - const Offset(30, 0),
    pointer: 1,
  );
  final second = await tester.startGesture(
    center + const Offset(30, 0),
    pointer: 2,
  );
  await first.moveBy(const Offset(-35, 0));
  await second.moveBy(const Offset(35, 0));
  await first.moveBy(const Offset(-35, 0));
  await second.moveBy(const Offset(35, 0));
  await tester.pump();
  await first.up();
  await second.up();
}

class _VenueBundle extends CachingAssetBundle {
  _VenueBundle(this.floors, {this.previews = const {}});

  final Set<VenueFloor> floors;
  final Set<VenueFloor> previews;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        for (final floor in floors)
          floor.asset: [
            {'asset': floor.asset},
          ],
        for (final floor in previews)
          floor.previewAsset: [
            {'asset': floor.previewAsset},
          ],
      })!;
    }
    if (floors.any((floor) => floor.asset == key) ||
        previews.any((floor) => floor.previewAsset == key)) {
      return ByteData.sublistView(_sampleImage);
    }
    return rootBundle.load(key);
  }
}
