import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/venue/venue_maps_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Hostel is an online guide, not a bundled floor plan', (
    tester,
  ) async {
    final requested = <VenueFloor>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: VenueMapsScreen(
          loadFloor: (floor) async {
            requested.add(floor);
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requested, [VenueFloor.ground]);

    await tester.tap(find.byKey(const ValueKey('venue-map-hostel')));
    await tester.pumpAndSettle();
    final details = find.byKey(const ValueKey('venue-accommodation-details'));
    expect(
      find.descendant(
        of: details,
        matching: find.text('Danhostel Vejen Sport'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: details,
        matching: find.text('Petersmindevej 5A, 6600 Vejen'),
      ),
      findsOneWidget,
    );
    expect(find.text('Walking directions'), findsOneWidget);
    expect(find.text('Virtual tour'), findsOneWidget);
    expect(find.textContaining('No indoor floor plan'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(requested, [VenueFloor.ground]);
    expect(VenueFloor.floorPlans, isNot(contains(VenueFloor.hostel)));

    expect(find.byKey(const ValueKey('venue-map-basement')), findsNothing);
    final mainVenue = find.byKey(const ValueKey('venue-map-mainVenue'));
    await tester.ensureVisible(mainVenue);
    await tester.pumpAndSettle();
    await tester.tap(mainVenue);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Basement'));
    await tester.pumpAndSettle();
    expect(find.text('Virtual tour'), findsNothing);
    expect(requested, [
      VenueFloor.ground,
      VenueFloor.ground,
      VenueFloor.basement,
    ]);
  });

  testWidgets(
    'Hotel has no PDF button even if a plan is missing and routes to the hotel',
    (tester) async {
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
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('venue-map-hotel')));
      await tester.pumpAndSettle();

      final details = find.byKey(const ValueKey('venue-accommodation-details'));
      expect(
        find.descendant(of: details, matching: find.text('Sportshotel Vejen')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: details,
          matching: find.text('Jacob Gades Allé 1, 6600 Vejen'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('This floor plan is not included in this build.'),
        findsOneWidget,
      );
      expect(requested, [VenueFloor.ground, VenueFloor.hotelGround]);

      expect(find.text('Open floor plans (PDF)'), findsNothing);
      await tester.ensureVisible(find.text('Walking directions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Walking directions'));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      expect(opened.last.queryParameters['travelmode'], 'walking');
      expect(
        opened.last.queryParameters['destination'],
        'Sportshotel Vejen, Jacob Gades Allé 1, 6600 Vejen',
      );
    },
  );

  testWidgets(
    'Hotel switches between embedded plans and opens either full screen',
    (tester) async {
      final requested = <VenueFloor>[];
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLttAAAAABJRU5ErkJggg==',
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: VenueMapsScreen(
            loadFloor: (floor) async {
              requested.add(floor);
              return bytes;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('venue-map-hotel')));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Sportshotel Vejen · Ground floor'),
        findsWidgets,
      );
      expect(find.text('Open floor plans (PDF)'), findsNothing);
      final viewer = find.byType(InteractiveViewer);
      expect(viewer, findsOneWidget);
      final zoom = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      await tester.ensureVisible(find.byTooltip('Zoom in'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Zoom in'));
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
      await tester.ensureVisible(find.text('First floor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('First floor'));
      await tester.pumpAndSettle();
      expect(zoom.value.getMaxScaleOnAxis(), 1);
      expect(requested, [
        VenueFloor.ground,
        VenueFloor.hotelGround,
        VenueFloor.hotelFirst,
      ]);
      await tester.ensureVisible(viewer);
      await tester.pumpAndSettle();
      await tester.tap(viewer);
      await tester.pumpAndSettle();
      expect(find.text('Sportshotel Vejen · First floor'), findsOneWidget);
      expect(find.byTooltip('Rotate map'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
