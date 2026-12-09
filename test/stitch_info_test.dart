import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/contacts/contact_share_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/venue/venue_maps_screen.dart';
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
    final settings = find.byKey(const Key('info-settings'));
    final about = find.byKey(const Key('info-about'));
    await tester.scrollUntilVisible(
      about,
      140,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.getTopLeft(about).dy,
      closeTo(tester.getBottomLeft(settings).dy + 1, 2),
    );
    expect(find.text('A Week in Copenhagen'), findsNothing);
    expect(find.text('Travel & nearby'), findsOneWidget);
    expect(find.text('Travel to Vejen'), findsNothing);
    expect(find.text('Plan a train journey with DSB'), findsNothing);
    expect(find.text('Accessibility guide'), findsOneWidget);
    expect(find.text('Meals & practical essentials'), findsOneWidget);
    expect(find.text('What works offline'), findsNothing);
    expect(find.text('Information desk & FAQ'), findsOneWidget);
    expect(find.text('Organizers'), findsOneWidget);
    expect(find.text('Safety & care team'), findsNothing);
    double y(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(y('Safety on site'), lessThan(y('Venue & room maps')));
    expect(y('Safety hosts'), closeTo(y('Quiet spaces'), 1));
    expect(y('Meals & practical essentials'), lessThan(y('Event contacts')));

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
      expect(find.text('Quiet Lounge'), findsOneWidget);
      expect(find.text('Sleeping areas'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('quiet-spaces-safety-hosts')));
      expect(find.text('safe@knudepunkt27.dk'), findsOneWidget);
    },
  );

  testWidgets('travel and safety open external apps and retain copy actions', (
    tester,
  ) async {
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    final opened = <String>[];
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const composer = MethodChannel('kp_sk/taxi_sms');
    messenger.setMockMethodCallHandler(composer, (call) async => false);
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
      messenger.setMockMethodCallHandler(composer, null);
      messenger.setMockMethodCallHandler(launcher, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await _openInfo(tester);
    await _tap(tester, find.text('Travel & nearby'));
    expect(opened, isEmpty);
    Finder travelAction(String id) => find.byKey(Key('travel-$id'));
    await _tap(tester, travelAction('venue-directions'));
    final venue = Uri.parse(opened.last);
    expect(venue.host, 'www.google.com');
    expect(venue.path, '/maps/dir/');
    expect(venue.queryParameters['destination'], contains('Petersmindevej 1'));
    await _tap(tester, find.text('Travel to Vejen'));
    expect(opened.last, 'https://knudepunkt27.dk/practical-info/');
    await _tap(tester, find.text('Plan a train journey with DSB'));
    expect(opened.last, 'https://www.dsb.dk/en/');
    final beforeTaxis = opened.length;
    await _tap(tester, find.text('Dantaxi 67'));
    await _tap(tester, find.text('+45 28 14 98 98'));
    expect(opened, hasLength(beforeTaxis));
    await _tap(tester, travelAction('dantaxi-call'));
    expect(opened.last, 'tel:+4528149898');
    await _tap(tester, travelAction('dantaxi-sms'));
    expect(opened.last, 'sms:+4528149898');
    await _tap(tester, travelAction('fonix-sms'));
    expect(opened.last, 'sms:+4561481414');
    await _tap(tester, travelAction('fonix-call'));
    expect(opened.last, 'tel:+4561481414');
    await _tap(tester, travelAction('pizza-shot-call'));
    expect(opened.last, 'tel:+4575362222');
    await _tap(tester, travelAction('pizza-shot-menu'));
    expect(opened.last, 'https://pizzashot.dk/menu');
    await _tap(tester, travelAction('pizza-shot-directions'));
    final pizzaShotRoute = Uri.parse(opened.last);
    expect(pizzaShotRoute.path, '/maps/dir/');
    expect(
      pizzaShotRoute.queryParameters['destination'],
      contains('Pizza Shot'),
    );
    await _tap(tester, travelAction('viking-menu'));
    expect(opened.last, 'https://www.viking-pizza.dk/menukort');
    await _tap(tester, travelAction('viking-directions'));
    final vikingRoute = Uri.parse(opened.last);
    expect(vikingRoute.path, '/maps/dir/');
    expect(
      vikingRoute.queryParameters['destination'],
      contains('Viking Pizza'),
    );
    await _tap(tester, travelAction('rema-directions'));
    expect(
      Uri.parse(opened.last).queryParameters['destination'],
      contains('Askovvej 2A'),
    );
    await _tap(tester, travelAction('circle-k-directions'));
    expect(
      Uri.parse(opened.last).queryParameters['destination'],
      contains('Circle K Vejen'),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Safety hosts'));
    expect(find.text('safe@knudepunkt27.dk'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('safety-contact-email')));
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
    await _tap(tester, find.text('Organizers'));
    expect(find.text('info@knudepunkt27.dk'), findsOneWidget);
    expect(find.text('content@knudepunkt27.dk'), findsOneWidget);
    await _tap(tester, find.text('content@knudepunkt27.dk'));
    expect(opened.last, 'mailto:content@knudepunkt27.dk');
    await _tap(tester, find.byTooltip('Copy contact email').last);
    expect(copied.last, 'content@knudepunkt27.dk');
    final bridge = find.widgetWithText(ExpansionTile, 'Bridge Officers');
    await _tap(tester, find.text('Bridge Officers'));
    final bridgeName = find.text('Rebecca Møller Alkjær');
    expect(bridgeName, findsOneWidget);
    expect(tester.getTopLeft(bridgeName).dx, tester.getTopLeft(bridge).dx);
    expect(
      tester.getTopLeft(find.text('Bar, Content & Lounge')).dx,
      tester.getTopLeft(bridge).dx,
    );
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
    await _tap(tester, find.text('Can I bring my own alcohol?'));
    expect(
      find.textContaining('please only drink them in the apartments'),
      findsOneWidget,
    );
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
    await _tap(tester, find.byKey(const Key('more-event-updates')));
    expect(
      find.text('This app can’t receive organizer updates yet.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'About shows the installed version and retains an explicit email action',
    (tester) async {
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
      final version = find.text('Version 2.1.0+24');
      final title = tester.getTopLeft(find.text('Knudepunkt App'));
      final rocket = tester.getRect(find.byIcon(Icons.rocket_launch_outlined));
      expect(title.dx, greaterThan(rocket.right));
      expect(title.dy, closeTo(rocket.top, 0.01));
      expect(version, findsOneWidget);
      expect(tester.getTopLeft(version).dx, title.dx);
      expect(find.byKey(const Key('not-a-hero-logo')), findsOneWidget);
      expect(find.text('app@notahero.dk'), findsNothing);
      expect(find.byTooltip('Copy developer email'), findsNothing);
      expect(find.text('Write feedback'), findsNothing);
      final email = find.widgetWithText(FilledButton, 'Send feedback by email');
      final button = tester.widget<FilledButton>(email);
      expect(button.style?.backgroundColor?.resolve({})?.a, 1);
      await _tap(tester, email);
      expect(opened, [
        'mailto:app@notahero.dk?subject=Feedback%20to%20Knud.app',
      ]);
      expect(copied, isEmpty);
      expect(find.text('Knudepunkt App'), findsOneWidget);
      expect(find.text('App feedback'), findsOneWidget);
    },
  );

  testWidgets('downloaded files are managed from Settings, not More', (
    tester,
  ) async {
    await _openInfo(tester);
    expect(find.text('What works offline'), findsNothing);
    await _openDownloads(tester);
    expect(find.widgetWithText(AppBar, 'Offline downloads'), findsOneWidget);
    expect(find.text('Offline status'), findsOneWidget);
    expect(find.text('Not saved for offline use.'), findsOneWidget);
    expect(find.textContaining('Total book file size: 0 B.'), findsOneWidget);
    expect(find.text('No downloaded files yet.'), findsOneWidget);
  });

  testWidgets('Info and Downloads fit a dark narrow screen at 200% text', (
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
    final feedback = find.text('Send feedback by email');
    await tester.scrollUntilVisible(feedback, 140, scrollable: listScroll);
    await tester.pumpAndSettle();
    expect(feedback.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _openDownloads(tester);
    expect(find.widgetWithText(AppBar, 'Offline downloads'), findsOneWidget);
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
    expect(find.textContaining('offer emotional support'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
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

Future<void> _openDownloads(WidgetTester tester) async {
  final settings = find.byKey(const Key('info-settings'));
  await tester.scrollUntilVisible(
    settings,
    140,
    scrollable: find.byType(Scrollable).first,
  );
  await _tap(tester, settings);
  final downloads = find.text('Offline downloads');
  await tester.scrollUntilVisible(
    downloads,
    140,
    scrollable: find.byType(Scrollable).first,
  );
  await _tap(tester, downloads);
}

Future<void> _openAbout(WidgetTester tester) async {
  final about = find.byKey(const Key('info-about'));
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
