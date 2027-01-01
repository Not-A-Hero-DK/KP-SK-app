import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/app/guide_header_style.dart';
import 'package:kp_sk_app/features/contacts/contact_share_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/info/information_screen.dart';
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
    expect(find.text('Meals & Practicals'), findsOneWidget);
    expect(find.text('What works offline'), findsNothing);
    expect(find.text('Information desk & FAQ'), findsOneWidget);
    expect(find.text('Organizers'), findsOneWidget);
    expect(find.text('Safety & care team'), findsNothing);
    double y(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(y('Safety on site'), lessThan(y('Venue & room maps')));
    expect(y('Safety hosts'), closeTo(y('Quiet spaces'), 1));
    expect(y('Meals & Practicals'), lessThan(y('Event contacts')));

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
      expect(find.text('Safety Policies'), findsNothing);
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
    final policy = find.byKey(const Key('safety-policies-link'));
    expect(
      find.descendant(of: find.byType(GuidePageHeader), matching: policy),
      findsOneWidget,
    );
    expect(
      find.descendant(of: policy, matching: find.byIcon(Icons.open_in_new)),
      findsOneWidget,
    );
    await _tap(tester, policy);
    expect(opened.skip(opened.length - 2), [
      'mailto:safe@knudepunkt27.dk',
      'https://knudepunkt27.dk/safety-and-policies/',
    ]);
    await _tap(tester, find.byTooltip('Copy contact email'));
    expect(find.byTooltip('Copy official source link'), findsNothing);
    expect(copied, ['safe@knudepunkt27.dk']);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Organizers'));
    expect(find.text('info@knudepunkt27.dk'), findsOneWidget);
    expect(find.text('content@knudepunkt27.dk'), findsOneWidget);
    final organizersWebsite = find.byKey(const Key('organizers-website-link'));
    expect(
      find.descendant(
        of: find.byType(GuidePageHeader),
        matching: organizersWebsite,
      ),
      findsOneWidget,
    );
    await _tap(tester, organizersWebsite);
    expect(opened.last, 'https://knudepunkt27.dk/contact/');
    for (final (kind, address) in [
      ('info', 'info@knudepunkt27.dk'),
      ('content', 'content@knudepunkt27.dk'),
    ]) {
      await _tap(tester, find.byKey(Key('organizers-$kind-email')));
      expect(opened.last, 'mailto:$address');
      final previous = opened.length;
      await _tap(tester, find.byKey(Key('organizers-$kind-copy')));
      expect(copied.last, address);
      expect(opened, hasLength(previous), reason: 'copy must not launch mail');
    }
    final bridge = find.widgetWithText(ExpansionTile, 'Bridge Officers');
    await _tap(tester, find.text('Bridge Officers'));
    final bridgeName = find.text('Rebecca Møller Alkjær');
    expect(bridgeName, findsOneWidget);
    expect(tester.getTopLeft(bridgeName).dx, tester.getTopLeft(bridge).dx);
    expect(
      tester.getTopLeft(find.text('Bar, Content & Lounge')).dx,
      tester.getTopLeft(bridge).dx,
    );
    await _tap(tester, find.text('Bridge Officers'));
    await _tap(tester, find.text('Sector Officers'));
    expect(
      tester.getTopLeft(find.text('Mads Heimdal Thy')).dx,
      tester.getTopLeft(bridge).dx,
    );
    await _tap(tester, find.text('Sector Officers'));
    final credits = find.byKey(const Key('full-organizer-credits-link'));
    await tester.scrollUntilVisible(credits, 100);
    expect(find.text('Crew'), findsNothing);
    expect(find.text('Full Organizer Credits'), findsOneWidget);
    expect(
      find.descendant(of: credits, matching: find.byIcon(Icons.open_in_new)),
      findsOneWidget,
    );
    await _tap(tester, credits);
    expect(opened.last, 'https://knudepunkt27.dk/about-knudepunkt-2027/');
  });

  testWidgets('Travel & nearby fits a narrow phone with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openInfo(tester, const Size(320, 740));
    await _tap(tester, find.text('Travel & nearby'));
    expect(find.text('Vejen Idrætscenter'), findsOneWidget);
    for (final (id, icon) in [
      ('pizza-shot', Icons.local_pizza_outlined),
      ('viking', Icons.local_pizza_outlined),
      ('rema', Icons.shopping_basket_outlined),
      ('netto', Icons.shopping_basket_outlined),
    ]) {
      final category = find.byKey(Key('travel-$id-category'));
      await tester.scrollUntilVisible(category, 160);
      expect(tester.widget<Icon>(category).icon, icon);
    }
    expect(
      find.text('Walking distances from Vejen Idrætscenter'),
      findsNothing,
    );
    await tester.scrollUntilVisible(find.text('Netto Centerarkaden'), 120);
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
    await _tap(tester, find.text('Information desk & FAQ'));
    expect(find.text('Information desk & FAQ'), findsOneWidget);
    final email = find.byKey(const Key('information-desk-email'));
    final copy = find.byKey(const Key('information-desk-copy'));
    expect(email.hitTestable(), findsOneWidget);
    await _tap(tester, copy);
    expect(copied, ['info@knudepunkt27.dk']);
    expect(opened, isEmpty);
    await _tap(tester, email);
    expect(opened.last, 'mailto:info@knudepunkt27.dk');
    expect(find.textContaining('Participant Support'), findsOneWidget);
    expect(find.textContaining('Arrive from 15:00 Thursday'), findsNothing);
    await _tap(tester, find.text('When can I arrive?'));
    expect(find.textContaining('Arrive from 15:00 Thursday'), findsOneWidget);
    await _tap(tester, find.text('Can I bring my own alcohol?'));
    expect(
      find.textContaining('please only drink them in the apartments'),
      findsOneWidget,
    );
    final faqLink = find.byKey(const Key('information-desk-faq-link'));
    expect(
      find.descendant(of: find.byType(GuidePageHeader), matching: faqLink),
      findsOneWidget,
    );
    expect(
      find.descendant(of: faqLink, matching: find.text('FAQ')),
      findsOneWidget,
    );
    expect(find.text('Official FAQ'), findsNothing);
    await _tap(tester, faqLink);
    expect(opened.last, 'https://knudepunkt27.dk/faqs/');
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
      final website = find.byKey(const Key('about-app-website'));
      expect(find.byTooltip('Open app website'), findsOneWidget);
      expect(opened, isEmpty);
      await _tap(tester, website);
      expect(opened, ['https://notahero.dk/apps/knudepunkt']);
      final version = find.text('Version 2.1.0+24');
      final title = tester.getTopLeft(find.text('Knudepunkt App'));
      final rocket = tester.getRect(find.byIcon(Icons.rocket_launch_outlined));
      expect(title.dx, greaterThan(rocket.right));
      expect(title.dy, closeTo(rocket.top, 0.01));
      expect(version, findsOneWidget);
      expect(tester.getTopLeft(version).dx, title.dx);
      expect(find.byKey(const Key('not-a-hero-logo')), findsOneWidget);
      final developer = find.byKey(const Key('about-developer-credit'));
      final organizer = find.byKey(const Key('about-organizer-contact'));
      final questions = find.textContaining(
        'venue, ticket, or program questions',
      );
      expect(find.descendant(of: developer, matching: questions), findsNothing);
      expect(
        find.descendant(of: organizer, matching: questions),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(organizer).dy,
        greaterThan(tester.getBottomLeft(developer).dy),
      );
      expect(find.text('app@notahero.dk'), findsNothing);
      expect(find.byTooltip('Copy developer email'), findsNothing);
      expect(find.text('Write feedback'), findsNothing);
      final email = find.widgetWithText(FilledButton, 'Send feedback by email');
      final button = tester.widget<FilledButton>(email);
      expect(button.style?.backgroundColor?.resolve({})?.a, 1);
      await _tap(tester, email);
      expect(opened, [
        'https://notahero.dk/apps/knudepunkt',
        'mailto:app@notahero.dk?subject=Feedback%20to%20Knud.app',
      ]);
      expect(copied, isEmpty);
      expect(find.text('Knudepunkt App'), findsOneWidget);
      expect(find.text('App feedback'), findsOneWidget);
    },
  );

  testWidgets('About website failure is recoverable at 320px and 200% text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    final opened = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      expect(call.method, 'launch');
      expect(call.arguments['useWebView'], isFalse);
      opened.add(call.arguments['url'] as String);
      return false;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('da'),
        theme: ConferenceEdition.kp2027.theme(
          Brightness.light,
          colourBlind: false,
        ),
        home: const AboutConferenceScreen(),
      ),
    );
    await tester.pumpAndSettle();
    final website = find.byKey(const Key('about-app-website'));
    expect(find.byTooltip('Åbn appens hjemmeside'), findsOneWidget);
    expect(website.hitTestable(), findsOneWidget);
    expect(tester.getSize(website).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(website).height, greaterThanOrEqualTo(48));
    expect(opened, isEmpty);
    await tester.tap(website);
    await tester.pumpAndSettle();
    expect(opened, ['https://notahero.dk/apps/knudepunkt']);
    expect(
      find.text('Kunne ikke åbne linket på denne enhed.'),
      findsOneWidget,
    );
    expect(website.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('downloaded files are managed from Settings, not More', (
    tester,
  ) async {
    await _openInfo(tester);
    expect(find.text('What works offline'), findsNothing);
    await tester.runAsync(() async {
      await _openDownloads(tester);
      for (
        var attempt = 0;
        attempt < 30 &&
            find.text('No downloaded files yet.').evaluate().isEmpty;
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await tester.pump();
      }
    });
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
