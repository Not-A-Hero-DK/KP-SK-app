import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/info/information_screen.dart';
import 'package:kp_sk_app/l10n/conference_localizations.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'the new travel actions remain distinct and usable at Danish 320dp / 200%',
    (tester) async {
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      const composer = MethodChannel('kp_sk/taxi_sms');
      final messenger = tester.binding.defaultBinaryMessenger;
      final opened = <String>[];
      final copied = <String>[];
      messenger.setMockMethodCallHandler(composer, (call) async => false);
      messenger.setMockMethodCallHandler(launcher, (call) async {
        opened.add(call.arguments['url'] as String);
        return false;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add(call.arguments['text'] as String);
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(composer, null);
        messenger.setMockMethodCallHandler(launcher, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.binding.setSurfaceSize(const Size(320, 740));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const locale = Locale('da');
      final strings = lookupAppLocalizations(locale);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: conferenceLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: ConferenceEdition.kp2027.theme(
            Brightness.dark,
            colourBlind: false,
          ),
          home: Scaffold(body: InformationScreen(onSettings: () {})),
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.text(strings.travelNearby);
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();

      expect(find.text(strings.travelGettingHere), findsOneWidget);
      final book = find.byKey(const Key('travel-fonix-sms'));
      final call = find.byKey(const Key('travel-fonix-call'));
      final copy = find.byKey(const Key('travel-fonix-copy-number'));
      await tester.scrollUntilVisible(book, 100);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: book, matching: find.text('Bestil via SMS')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: call, matching: find.text('Ring ved spørgsmål')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: copy, matching: find.text('Kopiér nummer')),
        findsOneWidget,
      );
      for (final finder in [book, call, copy]) {
        expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(finder).width, greaterThanOrEqualTo(48));
        expect(tester.getRect(finder).left, greaterThanOrEqualTo(16));
        expect(tester.getRect(finder).right, lessThanOrEqualTo(304));
      }
      expect(
        tester.getTopLeft(call).dy,
        greaterThan(tester.getTopLeft(book).dy),
      );
      await tester.ensureVisible(book);
      await tester.pumpAndSettle();
      await tester.tap(book);
      await tester.pumpAndSettle();
      expect(opened, ['sms:+4561481414']);
      expect(find.text(strings.guideOpenLinkFailed), findsOneWidget);
      expect(copied, isEmpty);

      await tester.ensureVisible(copy);
      await tester.pumpAndSettle();
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(copied, ['+45 61 48 14 14']);
      final groceryDistance = find.byKey(
        const Key('travel-pizza-shot-walking-distance'),
      );
      await tester.scrollUntilVisible(groceryDistance, 150);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(groceryDistance).data, '(1,6 km)');
      expect(tester.getRect(groceryDistance).right, lessThanOrEqualTo(304));
      expect(
        tester.getTopLeft(groceryDistance).dy,
        tester.getTopLeft(find.text('Nørregade 19, 6600 Vejen')).dy,
      );
      final venueCharger = find.byKey(
        const Key('travel-ewii-walking-distance'),
      );
      await tester.scrollUntilVisible(venueCharger, 150);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(venueCharger).data, '(280 m)');
      expect(tester.takeException(), isNull);
    },
  );
}
