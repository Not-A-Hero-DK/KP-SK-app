import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/book/book_screen.dart';
import 'package:kp_sk_app/features/book/book_cover_cache.dart';
import 'package:kp_sk_app/features/book/book_cover_store_stub.dart';
import 'package:kp_sk_app/features/book/book_download_policy.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';
import 'package:kp_sk_app/l10n/conference_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'support/book_fixture.dart';

void main() {
  testWidgets('Danish 320 dp Settings keeps text controls usable at 200%', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    final prefs = ValueNotifier(const AppPreferences());
    addTearDown(prefs.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: conferenceLocalizationsDelegates,
        supportedLocales: const [Locale('da')],
        locale: const Locale('da'),
        theme: ThemeData.dark(),
        home: SettingsScreen(
          preferences: prefs,
          onChanged: (next) async {
            prefs.value = next;
            return true;
          },
          showDownloads: () {},
          requestReminderPermission: () async => true,
        ),
      ),
    );
    final list = find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    final increase = find.byKey(const Key('app-text-size-increase'));
    await tester.dragUntilVisible(
      increase.hitTestable(),
      list,
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(prefs.value.appTextPercent, 115);
    expect(find.text('Tekststørrelse i appen'), findsOneWidget);
    expect(find.text('Find din næste aktivitet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Stitch Settings groups real controls and fits narrow large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 690));
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final preferences = ValueNotifier(const AppPreferences());
      addTearDown(preferences.dispose);
      var openedOffline = false;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: conferenceLocalizationsDelegates,
          supportedLocales: const [Locale('en')],
          theme: ThemeData.dark(),
          home: SettingsScreen(
            preferences: preferences,
            onChanged: (value) async {
              preferences.value = value;
              return true;
            },
            showDownloads: () => openedOffline = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final list = find.byType(Scrollable).first;
      expect(find.text('Preferences'), findsOneWidget);
      final dark = find.widgetWithText(ChoiceChip, 'Dark');
      await tester.scrollUntilVisible(dark, 100, scrollable: list);
      await tester.tap(dark);
      await tester.pumpAndSettle();
      final switchTile = find.descendant(
        of: find.byKey(const Key('settings-accessibility-panel')),
        matching: find.byKey(const Key('colour-blind-palette')),
      );
      await tester.dragUntilVisible(
        switchTile.hitTestable(),
        list,
        const Offset(0, -120),
      );
      await tester.tap(switchTile);
      await tester.pumpAndSettle();
      expect(preferences.value.themeMode, ThemeMode.dark);
      expect(preferences.value.colourBlind, isTrue);
      expect(preferences.value.showBadgeText, isTrue);
      final badgeSwitch = find.byKey(const Key('show-badge-text'));
      final preview = find.byKey(const Key('programme-format-badge-preview'));
      await tester.dragUntilVisible(
        badgeSwitch.hitTestable(),
        list,
        const Offset(0, 120),
      );
      expect(preview, findsNothing);
      await tester.tap(badgeSwitch.hitTestable());
      await tester.pumpAndSettle();
      expect(preferences.value.showBadgeText, isFalse);
      expect(preferences.value.colourBlind, isTrue);
      await tester.tap(badgeSwitch.hitTestable());
      await tester.pumpAndSettle();
      expect(preferences.value.showBadgeText, isTrue);
      expect(preferences.value.colourBlind, isTrue);
      expect(preview, findsNothing);
      final offline = find.text('Offline downloads');
      await tester.dragUntilVisible(
        offline.hitTestable(),
        list,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(offline);
      expect(openedOffline, isTrue);
      // Calendar export belongs to My Schedule, never general settings.
      expect(find.text('About the app'), findsNothing);
      expect(find.text('Calendar export'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'focused reader has working footer appearance controls at large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: conferenceLocalizationsDelegates,
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: BookScreen(
              updates: savedFixtureBookUpdates(),
              covers: BookCoverCache(store: createBookCoverStore()),
              checkDownloadConnection: () async =>
                  BookDownloadConnection.offline,
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        for (
          var attempt = 0;
          attempt < 30 && find.text('Read offline').evaluate().isEmpty;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      expect(find.text('Conference Book'), findsOneWidget);
      expect(find.textContaining('EPUB preview'), findsNothing);
      expect(find.text('Digital edition'), findsNothing);
      final offline = find.text('Read offline');
      await tester.dragUntilVisible(
        offline.hitTestable(),
        find.byType(CustomScrollView),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(offline);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Serif / Sans'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sans-serif · System'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Theme'));
      await tester.pumpAndSettle();
      expect(find.text('Reading appearance'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Warm paper'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.textContaining('Sans-serif · Warm paper'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
