import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/info/information_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

const _source = 'https://knudepunkt27.dk/practical-info/';
const _guideLink = Key('offline-guide-official-website');

void main() {
  testWidgets('meals show the published local times without a network or tap', (
    tester,
  ) async {
    final opened = _captureLinks(tester);
    await _mount(tester);
    await _open(tester, 'Meals & practical essentials');

    expect(opened, isEmpty);
    expect(find.text('Meal schedule'), findsOneWidget);
    expect(find.text('Sunday breakfast'), findsOneWidget);
    expect(find.text('08:00–10:00'), findsOneWidget);
    expect(find.text('09:00–11:00'), findsOneWidget);
    expect(find.text('12:00–14:00'), findsOneWidget);
    expect(find.text('18:00–20:00'), findsOneWidget);
    expect(find.text('11:30–13:30'), findsNothing);
    expect(find.text('17:00–19:00'), findsNothing);

    final dietary = find.textContaining('vegan, gluten-free and lactose-free');
    await tester.ensureVisible(dietary);
    expect(dietary.hitTestable(), findsOneWidget);
    expect(find.text(_source), findsNothing);
    expect(find.byTooltip('Copy official source link'), findsNothing);
    expect(find.byTooltip('Open official website'), findsOneWidget);
    await tester.tap(find.byKey(_guideLink));
    await tester.pumpAndSettle();
    expect(opened, [_source]);
  });

  testWidgets(
    'accessibility details and website action fit 320px and 200% text',
    (tester) async {
      final opened = _captureLinks(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _mount(tester, size: const Size(320, 720), dark: true);
      await _open(tester, 'Accessibility guide');
      expect(opened, isEmpty);
      final list = find.byType(Scrollable).first;
      for (final needle in [
        'press box',
        '150 m',
        'earplugs',
        'require sobriety',
        'most hotel rooms',
        'info@knudepunkt27.dk',
      ]) {
        final match = find.textContaining(needle, findRichText: true);
        // The visible copy can use a capital letter at the start of a sentence.
        final target = needle == 'most hotel rooms'
            ? find.textContaining('Most hotel rooms')
            : match;
        await tester.scrollUntilVisible(target, 150, scrollable: list);
        await tester.pumpAndSettle();
        expect(target, findsOneWidget);
        expect(
          tester
              .getRect(find.byType(ListView))
              .overlaps(tester.getRect(target)),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      }

      expect(find.text(_source), findsNothing);
      expect(find.byTooltip('Copy official source link'), findsNothing);
      await tester.tap(find.text('info@knudepunkt27.dk'));
      await tester.pumpAndSettle();
      expect(opened.last, 'mailto:info@knudepunkt27.dk');
      expect(find.byKey(_guideLink).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(_guideLink));
      await tester.pumpAndSettle();
      expect(opened.last, _source);
    },
  );
}

List<String> _captureLinks(WidgetTester tester) {
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  final opened = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(launcher, (call) async {
    expect(call.method, 'launch');
    expect(call.arguments['useWebView'], isFalse);
    opened.add(call.arguments['url'] as String);
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
  return opened;
}

Future<void> _mount(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  bool dark = false,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      theme: ConferenceEdition.kp2027.theme(
        dark ? Brightness.dark : Brightness.light,
        colourBlind: false,
      ),
      home: Scaffold(
        body: InformationScreen(onSettings: () {}, onOffline: () {}),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, String title) async {
  final entry = find.text(title);
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  expect(entry.hitTestable(), findsOneWidget);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}
