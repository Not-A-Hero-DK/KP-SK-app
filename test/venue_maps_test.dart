import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/venue/venue_maps_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

final _sampleImage = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLttAAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an unapproved preview is hidden when previews are disabled', () async {
    final bundle = _VenueBundle({}, previews: VenueFloor.values.toSet());
    expect(await bundledVenueFloors(bundle, allowPreview: false), isEmpty);
    expect(await bundledVenueFloors(bundle), VenueFloor.values.toSet());
    expect(
      await loadBundledFloor(bundle, VenueFloor.basement, allowPreview: false),
      isNull,
    );
    expect(await loadBundledFloor(bundle, VenueFloor.basement), _sampleImage);
  });

  if (const bool.fromEnvironment('KP_EXPECT_LOCAL_VENUE_PREVIEW')) {
    test(
      'both actual bundled local maps decode to full-size images offline',
      () async {
        expect(await bundledVenueFloors(rootBundle), VenueFloor.values.toSet());
        for (final floor in VenueFloor.values) {
          final bytes = await loadBundledFloor(rootBundle, floor);
          expect(bytes, isNotNull);
          expect(bytes!.length, greaterThan(100000));
          final codec = await ui.instantiateImageCodec(bytes);
          final frame = await codec.getNextFrame();
          expect(frame.image.width, greaterThan(1000));
          expect(frame.image.height, greaterThan(1000));
          frame.image.dispose();
          codec.dispose();
        }
      },
    );
  }

  testWidgets('partial maps remain usable without an offline badge', (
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
    expect(find.text('Available offline'), findsNothing);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('viewer opens, switches and labels two bundled test maps', (
    tester,
  ) async {
    final bundle = _VenueBundle({}, previews: VenueFloor.values.toSet());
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
    expect(find.text('Available offline'), findsNothing);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final zoom = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    await tester.tap(find.byTooltip('Zoom in'));
    expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Basement'));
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
    'full-screen map rotates in portrait and zooms with two touches',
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
      await tester.tap(find.text('Open full screen'));
      await tester.pumpAndSettle();
      final viewer = find.byType(InteractiveViewer);
      expect(
        tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns,
        1,
      );
      final zoom = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      expect(tester.getSize(viewer).width, 390);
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
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
      await first.up();
      await second.up();
      await tester.tap(find.byTooltip('Rotate map'));
      await tester.pumpAndSettle();
      expect(zoom.value.getMaxScaleOnAxis(), 1);
      expect(
        tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns,
        2,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Open full screen'), findsOneWidget);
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
    final zoom = tester
        .widget<InteractiveViewer>(map)
        .transformationController!;
    await tester.tap(find.byTooltip('Zoom in'));
    expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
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
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final zoom = tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
      await tester.tap(find.byTooltip('Zoom in'));
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Basement'));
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
