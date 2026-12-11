import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/info/information_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

const _composer = MethodChannel('kp_sk/taxi_sms');
const _links = MethodChannel('plugins.flutter.io/url_launcher');

void main() {
  testWidgets('taxi payment badges match each operator', (tester) async {
    await _openTravel(tester);
    final dantaxi = find.byKey(const Key('travel-dantaxi-payment-methods'));
    final fonix = find.byKey(const Key('travel-fonix-payment-methods'));
    Finder method(Finder card, String label) =>
        find.descendant(of: card, matching: find.text(label));

    await tester.scrollUntilVisible(dantaxi, 120);
    expect(method(dantaxi, 'Card'), findsOneWidget);
    expect(method(dantaxi, 'Visa/Dankort'), findsOneWidget);
    expect(method(dantaxi, 'MobilePay'), findsOneWidget);
    expect(method(dantaxi, 'Cash (DKK)'), findsOneWidget);
    expect(method(dantaxi, 'Apple Pay'), findsOneWidget);
    expect(method(dantaxi, 'Google Pay'), findsOneWidget);

    await tester.scrollUntilVisible(fonix, 120);
    for (final name in [
      'Visa',
      'Mastercard',
      'Apple Pay',
      'Google Pay',
      'Cash (DKK)',
      'No MobilePay',
    ]) {
      expect(method(fonix, name), findsOneWidget);
    }
    expect(method(fonix, 'MobilePay'), findsNothing);
  });

  testWidgets('Fønix opens an editable draft with only the four labels', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final drafts = <MethodCall>[];
    final links = <MethodCall>[];
    final copied = <String>[];
    messenger.setMockMethodCallHandler(_composer, (call) async {
      drafts.add(call);
      return true;
    });
    messenger.setMockMethodCallHandler(_links, (call) async {
      links.add(call);
      return false;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(_composer, null);
      messenger.setMockMethodCallHandler(_links, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await _openTravel(tester);
    final book = find.byKey(const Key('travel-fonix-sms'));
    await _tap(tester, book);
    const body = 'Name:\nPickup address:\nPickup time:\nNumber of passengers:';
    expect(drafts, hasLength(1));
    expect(drafts.single.method, 'compose');
    expect(drafts.single.arguments, {'recipient': '+4561481414', 'body': body});
    expect(links, isEmpty);
    expect(copied, isEmpty);

    final copy = find.byKey(const Key('travel-fonix-copy-sms-template'));
    await _tap(tester, copy);
    expect(copied, [body]);
    expect(drafts, hasLength(1));
    expect(links, isEmpty);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openTravel(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      theme: ConferenceEdition.kp2027.theme(
        Brightness.light,
        colourBlind: false,
      ),
      home: Scaffold(body: InformationScreen(onSettings: () {})),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Travel & nearby'));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 110);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
