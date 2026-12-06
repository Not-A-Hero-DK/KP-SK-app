import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/book/book_screen.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const [Locale('en')],
          theme: ThemeData.dark(),
          home: SettingsScreen(
            preferences: preferences,
            onChanged: (value) async {
              preferences.value = value;
              return true;
            },
            showOfflineGuide: () => openedOffline = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final list = find.byType(Scrollable).first;
      expect(find.text('Appearance & accessibility'), findsOneWidget);
      final dark = find.widgetWithText(ChoiceChip, 'Dark');
      await tester.scrollUntilVisible(dark, 100, scrollable: list);
      await tester.tap(dark);
      await tester.pumpAndSettle();
      final switchTile = find.byType(SwitchListTile);
      await tester.scrollUntilVisible(switchTile, 100, scrollable: list);
      await tester.tap(switchTile);
      await tester.pumpAndSettle();
      expect(preferences.value.themeMode, ThemeMode.dark);
      expect(preferences.value.colourBlind, isTrue);
      final offline = find.text('Offline downloads');
      await tester.dragUntilVisible(
        offline.hitTestable(),
        list,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(offline);
      expect(openedOffline, isTrue);
      await tester.scrollUntilVisible(
        find.text('Calendar export'),
        100,
        scrollable: list,
      );
      final export = find.widgetWithText(ListTile, 'Export entire programme');
      await tester.scrollUntilVisible(export, 100, scrollable: list);
      expect(tester.widget<ListTile>(export).enabled, isFalse);
      expect(
        find.text('There are no scheduled sessions to export.'),
        findsOneWidget,
      );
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
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: [Locale('en')],
          home: Scaffold(body: BookScreen(preview: true)),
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
