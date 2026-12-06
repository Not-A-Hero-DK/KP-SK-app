import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/info/information_screen.dart';
import 'package:kp_sk_app/features/contacts/contact_share_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/venue/venue_maps_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  testWidgets('More shows safety, practical entries and contacts directly', (
    tester,
  ) async {
    await _openInfo(tester, const Size(430, 1200));
    expect(find.byKey(const Key('more-heading')), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-search')), findsNothing);
    expect(find.text('Practical Guide'), findsNothing);
    expect(find.text('About Knudepunkt'), findsNothing);
    expect(find.text('A Week in Copenhagen'), findsNothing);
    expect(find.text('Travel & nearby'), findsOneWidget);
    expect(find.text('Travel to Vejen'), findsNothing);
    expect(find.text('Plan a train journey with DSB'), findsNothing);
    expect(find.text('Accessibility guide'), findsOneWidget);
    expect(find.text('Meals & practical essentials'), findsOneWidget);
    expect(find.text('What works offline'), findsOneWidget);
    expect(find.text('Information desk & FAQ'), findsOneWidget);
    expect(find.text('Organisers'), findsOneWidget);
    expect(find.text('Safety & care team'), findsNothing);
    double y(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(y('Safety on site'), lessThan(y('Venue & room maps')));
    expect(y('Safety hosts'), closeTo(y('Quiet spaces'), 1));
    expect(y('What works offline'), lessThan(y('Event contacts')));

    await _tap(tester, find.text('Venue & room maps'));
    expect(find.byType(VenueMapsScreen), findsOneWidget);
  });

  testWidgets(
    'quiet spaces has its own offline detail without duplicate safety policy',
    (tester) async {
      await _openInfo(tester);
      await _tap(tester, find.text('Quiet spaces'));
      expect(find.textContaining('break from noise'), findsOneWidget);
      expect(find.text('safe@knudepunkt27.dk'), findsNothing);
      expect(find.text('Safety policies'), findsNothing);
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
    await _tap(tester, find.text('Travel & nearby'));
    expect(opened, isEmpty);
    await _tap(tester, find.text('Petersmindevej 1, 6600 Vejen'));
    final venue = Uri.parse(opened.last);
    expect(venue.host, 'www.google.com');
    expect(venue.path, '/maps/dir/');
    expect(venue.queryParameters['destination'], contains('Petersmindevej 1'));
    await _tap(tester, find.text('Travel to Vejen'));
    expect(opened.last, 'https://knudepunkt27.dk/practical-info/');
    await _tap(tester, find.text('Plan a train journey with DSB'));
    expect(opened.last, 'https://www.dsb.dk/en/');
    await _tap(tester, find.text('Dantaxi 67 · +45 28 14 98 98'));
    expect(opened.last, 'tel:+4528149898');
    await _tap(tester, find.text('Fønix Taxa · SMS +45 61 48 14 14'));
    expect(opened.last, 'sms:+4561481414');
    await _tap(tester, find.text('+45 75 36 22 22'));
    expect(opened.last, 'tel:+4575362222');
    await _tap(tester, find.text('REMA 1000'));
    expect(
      Uri.parse(opened.last).queryParameters['destination'],
      contains('Askovvej 2A'),
    );
    await _tap(tester, find.text('Circle K Vejen'));
    expect(
      Uri.parse(opened.last).queryParameters['destination'],
      contains('Circle K Vejen'),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Safety hosts'));
    await _tap(tester, find.text('safe@knudepunkt27.dk'));
    await _tap(tester, find.text('Safety policies'));
    expect(opened.skip(opened.length - 2), [
      'mailto:safe@knudepunkt27.dk',
      'https://knudepunkt27.dk/safety-and-policies/',
    ]);
    await _tap(tester, find.byTooltip('Copy contact email'));
    await _tap(tester, find.byTooltip('Copy official source link'));
    expect(copied, [
      'safe@knudepunkt27.dk',
      'https://knudepunkt27.dk/safety-and-policies/',
    ]);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Organisers'));
    expect(find.text('info@knudepunkt27.dk'), findsOneWidget);
    expect(find.text('content@knudepunkt27.dk'), findsOneWidget);
    await _tap(tester, find.text('content@knudepunkt27.dk'));
    expect(opened.last, 'mailto:content@knudepunkt27.dk');
    await _tap(tester, find.byTooltip('Copy contact email').last);
    expect(copied.last, 'content@knudepunkt27.dk');
    await _tap(tester, find.text('Bridge Officers'));
    expect(find.text('Rebecca Møller Alkjær'), findsOneWidget);
  });

  testWidgets('Travel & nearby fits a narrow phone with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openInfo(tester, const Size(320, 740));
    await _tap(tester, find.text('Travel & nearby'));
    expect(find.text('Vejen Idrætscenter'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Netto Centerarkaden'), 160);
    await tester.pumpAndSettle();
    expect(find.text('Netto Centerarkaden').hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Circle K Vejen'), 160);
    await tester.pumpAndSettle();
    expect(find.text('Circle K Vejen').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Information desk opens local expandable answers', (
    tester,
  ) async {
    await _openInfo(tester);
    await _tap(tester, find.text('Information desk & FAQ'));
    expect(find.text('Information desk & FAQ'), findsOneWidget);
    expect(find.textContaining('Participant Support'), findsOneWidget);
    expect(find.textContaining('Arrive from 15:00 Thursday'), findsNothing);
    await _tap(tester, find.text('When can I arrive?'));
    expect(find.textContaining('Arrive from 15:00 Thursday'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Official FAQ'), 140);
    expect(find.text('Official FAQ').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('More opens both social tools and truthful updates', (
    tester,
  ) async {
    await _openInfo(tester, const Size(430, 1200), _ContactStore());
    await _tap(tester, find.text('Share my contact'));
    expect(find.byType(ContactShareScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Contacts'));
    expect(find.byType(SavedContactsScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Event updates'));
    expect(
      find.text('This app can’t receive organiser updates yet.'),
      findsOneWidget,
    );
  });

  testWidgets('About shows the installed version and opens draft email links', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'Knudepunkt',
      packageName: 'test.knudepunkt',
      version: '2.1.0',
      buildNumber: '24',
      buildSignature: '',
    );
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
    await _openAbout(tester);
    expect(find.text('Version 2.1.0+24'), findsOneWidget);
    expect(find.byKey(const Key('not-a-hero-logo')), findsOneWidget);
    await _tap(tester, find.text('app@notahero.dk'));
    await _tap(tester, find.byTooltip('Copy developer email'));
    await _tap(tester, find.text('Give app feedback'));
    expect(opened, [
      'mailto:app@notahero.dk',
      'mailto:app@notahero.dk?subject=Feedback%20to%20Knud.app',
    ]);
    expect(copied, ['app@notahero.dk']);
  });

  testWidgets('Info reaches the shared offline checklist and opens settings', (
    tester,
  ) async {
    await _openInfo(tester);
    await _tap(tester, find.text('What works offline'));
    expect(find.widgetWithText(AppBar, 'What works offline'), findsOneWidget);
    expect(find.text('Programme & My schedule'), findsOneWidget);
    expect(find.text('Available offline'), findsNothing);
    expect(find.text('First launch offline'), findsNothing);
    await _tap(tester, find.text('Venue & room maps'));
    expect(find.byType(VenueMapsScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('info-settings')));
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
    final title = find.byKey(const Key('more-heading'));
    expect(Theme.of(tester.element(title)).brightness, Brightness.dark);
    expect(
      tester.getTopLeft(find.text('Safety hosts')).dy,
      lessThan(tester.getTopLeft(find.text('Quiet spaces')).dy),
    );
    expect(tester.takeException(), isNull);
    await _openAbout(tester);
    final listScroll = find.byType(Scrollable).first;
    final feedback = find.text('Give app feedback');
    await tester.scrollUntilVisible(feedback, 140, scrollable: listScroll);
    await tester.pumpAndSettle();
    expect(feedback.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    final offline = find.text('What works offline');
    await tester.scrollUntilVisible(
      offline,
      -140,
      scrollable: find.byType(Scrollable).first,
    );
    await _tap(tester, offline);
    expect(find.widgetWithText(AppBar, 'What works offline'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide guide details stay in a centered readable column', (
    tester,
  ) async {
    await _openInfo(tester, const Size(1440, 1000));
    await _tap(tester, find.text('Safety hosts'));
    final topic = find.byType(ListView);
    expect(tester.getSize(topic).width, lessThanOrEqualTo(720));
    expect(tester.getCenter(topic).dx, 720);
    expect(find.textContaining('offer support'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'offline programme keeps its ready copy and can retry a refresh',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var pending = Completer<List<Activity>>();
      final controller = ProgrammeController(
        const [],
        _Store(),
        {},
        refreshProgramme: () => pending.future,
        cacheTimestamp: () => DateTime.utc(2027, 3, 5),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OfflineStatusScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      final ready = find.text(
        'Uses the programme on this device and your saved stars.',
      );
      final refresh = find.widgetWithText(OutlinedButton, 'Refresh');
      expect(ready, findsWidgets);
      expect(tester.widget<OutlinedButton>(refresh).onPressed, isNotNull);
      final prior = controller.lastOnlineRefreshAt;
      expect(prior, DateTime.utc(2027, 3, 5));
      await tester.tap(refresh);
      await tester.pump();
      expect(tester.widget<OutlinedButton>(refresh).onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.completeError(StateError('simulated unavailable connection'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(controller.loadFailed, isTrue);
      expect(controller.lastOnlineRefreshAt, prior);
      expect(ready, findsWidgets);
      expect(
        find.text('Could not refresh the programme. Showing the saved copy.'),
        findsOneWidget,
      );
      expect(tester.widget<OutlinedButton>(refresh).onPressed, isNotNull);

      pending = Completer<List<Activity>>();
      await tester.tap(refresh);
      pending.complete(const []);
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not refresh'), findsNothing);
      expect(controller.lastOnlineRefreshAt, isNot(prior));
      expect(ready, findsWidgets);
    },
  );
}

Future<void> _openInfo(
  WidgetTester tester, [
  Size size = const Size(430, 1000),
  SavedContactsStore? contactsStore,
]) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ConferenceApp(store: _Store(), contactsStore: contactsStore),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
  await tester.pumpAndSettle();
}

Future<void> _openAbout(WidgetTester tester) async {
  final settings = find.byKey(const Key('info-settings'));
  await tester.scrollUntilVisible(
    settings,
    140,
    scrollable: find.byType(Scrollable).first,
  );
  await _tap(tester, settings);
  final about = find.text('About Knudepunkt');
  await tester.scrollUntilVisible(
    about,
    140,
    scrollable: find.byType(Scrollable).first,
  );
  await _tap(tester, about);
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

class _ContactStore implements SavedContactsStore {
  @override
  Future<List<SavedContact>> read() async => const [];

  @override
  Future<void> write(List<SavedContact> contacts) async {}
}
