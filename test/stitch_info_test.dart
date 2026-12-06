import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/venue/venue_maps_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Info starts with Practical Guide and keeps About last', (
    tester,
  ) async {
    await _openInfo(tester);
    expect(find.text('Info & Guide'), findsOneWidget);
    expect(find.text('Venues & travel'), findsOneWidget);
    expect(find.text('Event contacts'), findsOneWidget);
    expect(find.text('About KP / SK'), findsOneWidget);
    expect(find.text('A Week in Copenhagen'), findsNothing);

    expect(find.text('Vejen Sportscenter'), findsNothing);
    double y(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(y('Practical Guide'), lessThan(y('Travel to Vejen')));
    expect(y('What works offline'), lessThan(y('About KP / SK')));

    await _tap(tester, find.text('Practical Guide'));
    expect(find.text('Safety hosts & quiet spaces'), findsOneWidget);
    await _tap(tester, find.text('Venue & room maps'));
    expect(find.byType(VenueMapsScreen), findsOneWidget);
  });

  testWidgets(
    'guide search and source details work offline without invented directions',
    (tester) async {
      await _openInfo(tester);
      await _tap(tester, find.text('Practical Guide'));
      final search = find.byKey(const ValueKey('guide-search'));
      await tester.enterText(search, 'quiet');
      await tester.pumpAndSettle();
      expect(find.text('Safety hosts & quiet spaces'), findsOneWidget);
      expect(find.text('Venue & room maps'), findsNothing);
      await _tap(tester, find.text('Safety hosts & quiet spaces'));
      expect(find.text('safe@knudepunkt27.dk'), findsOneWidget);
      expect(find.text('Safety policies'), findsOneWidget);
      expect(find.textContaining('24/7'), findsNothing);
    },
  );

  testWidgets('travel and safety open external apps and retain copy actions', (
    tester,
  ) async {
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    final opened = <String>[];
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      expect(call.method, 'launch');
      expect(call.arguments['useWebView'], isFalse);
      opened.add(call.arguments['url'] as String);
      return true;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(launcher, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await _openInfo(tester);
    await _tap(tester, find.text('Travel to Vejen'));
    expect(opened, ['https://knudepunkt27.dk/practical-info/']);

    await _tap(tester, find.text('Practical Guide'));
    await _tap(tester, find.text('Plan a train journey with DSB'));
    expect(opened.last, 'https://www.dsb.dk/en');
    await _tap(tester, find.text('Safety hosts & quiet spaces'));
    await _tap(tester, find.text('safe@knudepunkt27.dk'));
    await _tap(tester, find.text('Safety policies'));
    expect(opened.skip(2), [
      'mailto:safe@knudepunkt27.dk',
      'https://knudepunkt27.dk/safety-and-policies/',
    ]);
    await _tap(tester, find.byTooltip('Copy contact email'));
    await _tap(tester, find.byTooltip('Copy official source link'));
    expect(copied, [
      'safe@knudepunkt27.dk',
      'https://knudepunkt27.dk/safety-and-policies/',
    ]);
  });

  testWidgets('Info reaches the shared offline checklist and opens settings', (
    tester,
  ) async {
    await _openInfo(tester);
    await _tap(tester, find.text('What works offline'));
    expect(find.text('Ready for offline use'), findsOneWidget);
    expect(find.text('Programme & My schedule'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('First launch offline'),
      140,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('First launch offline'), findsOneWidget);
    expect(find.textContaining('successful download first'), findsOneWidget);
    await _tap(tester, find.text('Venue & room maps'));
    expect(find.byType(VenueMapsScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Settings'));
    expect(find.text('Appearance & accessibility'), findsOneWidget);
  });

  testWidgets('Info and the checklist fit a dark narrow screen at 200% text', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openInfo(tester, const Size(320, 720));
    final title = find.text('Info & Guide');
    expect(Theme.of(tester.element(title)).brightness, Brightness.dark);
    expect(tester.takeException(), isNull);
    await _tap(tester, find.text('What works offline'));
    expect(find.text('Ready for offline use'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openInfo(
  WidgetTester tester, [
  Size size = const Size(430, 1000),
]) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ConferenceApp(store: _Store()));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(NavigationDestination, 'Info'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class _Store implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => <String>{};

  @override
  Future<void> write(Set<String> saved) async {}
}
