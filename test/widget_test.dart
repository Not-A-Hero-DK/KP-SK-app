import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/conference_api.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';

void main() {
  testWidgets('the app follows the device locale without a manual choice', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = [const Locale('da', 'DK')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await _start(tester, _MemoryStore());

    expect(find.text('Se programmet'), findsOneWidget);
    final nav = find.byType(NavigationBar);
    expect(Localizations.localeOf(tester.element(nav)), const Locale('da'));

    tester.platformDispatcher.localesTestValue = [
      const Locale('it', 'IT'),
      const Locale('da', 'DK'),
    ];
    await tester.pumpAndSettle();
    expect(find.text('Browse programme'), findsOneWidget);
    expect(Localizations.localeOf(tester.element(nav)), const Locale('en'));
  });

  testWidgets('Nynorsk is selectable and survives an app restart', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1250));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.localesTestValue = [const Locale('it', 'IT')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final prefs = _MemoryPreferences();
    Future<void> start() async {
      await tester.pumpWidget(
        ConferenceApp(
          store: _MemoryStore(),
          preferencesStore: prefs,
          backend: _ProgrammeBackend(),
        ),
      );
      await tester.pumpAndSettle();
    }

    await start();
    await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
    await tester.pumpAndSettle();
    final settings = find.byKey(const Key('info-settings'));
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    final picker = find.byKey(const Key('app-language-dropdown'));
    final dropdown = tester.widget<DropdownButton<String>>(picker);
    expect(dropdown.value, 'en');
    expect(prefs.value.languageCode, isNull);
    expect(dropdown.items!.map((choice) => choice.value), [
      'en',
      'da',
      'nb',
      'nn',
      'sv',
      'fi',
    ]);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(find.text('Phone language'), findsNothing);
    final flags = tester.widgetList<Image>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName.startsWith('assets/flags/'),
      ),
    );
    expect(
      flags.map((image) => (image.image as AssetImage).assetName).toSet(),
      {
        'gb',
        'dk',
        'no',
        'se',
        'fi',
      }.map((code) => 'assets/flags/$code.png').toSet(),
    );
    // Tapping the current fallback must still set an explicit override.
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(prefs.value.languageCode, 'en');
    tester.platformDispatcher.localesTestValue = [const Locale('da', 'DK')];
    await tester.pumpAndSettle();
    expect(Localizations.localeOf(tester.element(picker)), const Locale('en'));
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Norsk nynorsk').last);
    await tester.pumpAndSettle();
    expect(prefs.value.languageCode, 'nn');
    expect(
      Localizations.localeOf(tester.element(find.text('Norsk nynorsk'))),
      const Locale('nn'),
    );
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.localesTestValue = [const Locale('sv', 'SE')];
    await tester.pumpAndSettle();
    expect(
      Localizations.localeOf(tester.element(find.text('Norsk nynorsk'))),
      const Locale('nn'),
    );
    await tester.pumpWidget(const SizedBox());
    await start();
    expect(
      Localizations.localeOf(tester.element(find.byType(NavigationBar))),
      const Locale('nn'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('programme refreshes hourly only while foregrounded', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final backend = _CountingProgrammeBackend();
    await tester.pumpWidget(
      ConferenceApp(store: _MemoryStore(), backend: backend),
    );
    await tester.pumpAndSettle();
    expect(backend.fetches, 1);
    await tester.pump(const Duration(minutes: 59));
    expect(backend.fetches, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(backend.fetches, 2);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(hours: 2));
    expect(backend.fetches, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('programme header reports only the last successful fetch', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final backend = _CountingProgrammeBackend()..fail = true;
    await tester.pumpWidget(
      ConferenceApp(store: _MemoryStore(), backend: backend),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Programme'));
    await tester.pumpAndSettle();
    final stamp = find.byKey(const Key('programme-last-fetch'));
    expect(tester.widget<Text>(stamp).data, 'Never fetched');
    final refresh = find.byTooltip('Refresh programme');
    backend.fail = false;
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    final saved = tester.widget<Text>(stamp).data;
    expect(saved, startsWith('Last fetched:'));
    expect(saved, contains('at '));
    backend.fail = true;
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(stamp).data, saved);
  });

  testWidgets('browse the programme from the API and search by room', (
    tester,
  ) async {
    await _start(tester, _MemoryStore());
    expect(find.text('Browse programme'), findsOneWidget);
    await tester.tap(find.text('Browse programme'));
    await tester.pumpAndSettle();
    expect(find.text('Designing hopeful worlds'), findsOneWidget);
    expect(find.byKey(const Key('programme-view-menu')), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    final appContext = tester.element(find.byType(NavigationBar));
    expect(
      NavigationBarTheme.of(appContext).indicatorColor,
      isNot(Colors.transparent),
    );
    expect(find.byIcon(Icons.calendar_month), findsOneWidget);

    await tester.tap(find.text('Designing hopeful worlds'));
    await tester.pumpAndSettle();
    expect(find.textContaining('10:00–11:00'), findsOneWidget);
    expect(find.text('Room A'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Room B');
    await tester.pumpAndSettle();
    expect(find.text('Making space for newcomers'), findsOneWidget);
    expect(find.text('Designing hopeful worlds'), findsNothing);
  });

  testWidgets(
    'an unconnected build shows no demo activities and explains sign-in',
    (tester) async {
      await tester.pumpWidget(ConferenceApp(store: _MemoryStore()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Browse programme'));
      await tester.pumpAndSettle();
      expect(find.textContaining('connected to the programme'), findsOneWidget);
      expect(find.text('Designing hopeful worlds'), findsNothing);

      await tester.tap(find.widgetWithText(NavigationDestination, 'My KP'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Sign-in requires a connected build'),
        findsOneWidget,
      );
      expect(find.byType(TextFormField), findsNothing);
    },
  );

  testWidgets('saved activities survive a fresh launch and flag a clash', (
    tester,
  ) async {
    final store = _MemoryStore();
    await _start(tester, store);
    await tester.tap(find.text('Browse programme'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('save-https://example.test#1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-https://example.test#2')));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await _start(tester, store);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Programme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My schedule (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Designing hopeful worlds'), findsOneWidget);
    expect(find.text('Making space for newcomers'), findsOneWidget);
    expect(find.text('Overlaps another saved activity'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('save-https://example.test#2')));
    await tester.pumpAndSettle();
    expect(find.text('Making space for newcomers'), findsNothing);
    expect(find.text('Overlaps another saved activity'), findsNothing);
  });

  testWidgets('programme can switch to rooms and recover from no results', (
    tester,
  ) async {
    await _start(tester, _MemoryStore());
    await tester.tap(find.text('Browse programme'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('By room'),
        matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
      ),
    );
    await tester.pumpAndSettle();
    final listScroll = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Room A').first,
      150,
      scrollable: listScroll,
    );
    expect(find.text('Room A'), findsWidgets);
    await tester.drag(find.byType(ListView), const Offset(0, 1000));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, 'xyz no matching activities');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear all filters'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    final selectedRoom = find.byKey(const Key('programme-view-rooms'));
    final activeTile = find.descendant(
      of: selectedRoom,
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.selected == true,
      ),
    );
    expect(activeTile, findsOneWidget);
  });

  testWidgets(
    'room timetable shows a date and room values without layout errors',
    (tester) async {
      await _start(tester, _MemoryStore());
      await tester.tap(find.text('Browse programme'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('programme-view-menu')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.ancestor(
          of: find.text('Timetable'),
          matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
        ),
      );
      await tester.pumpAndSettle();
      final listScroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Room A'),
        140,
        scrollable: listScroll,
      );
      expect(find.textContaining('Room timetable'), findsOneWidget);
      expect(find.text('Room A'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('filter sheet applies selected categories on confirmation', (
    tester,
  ) async {
    await _start(tester, _MemoryStore());
    await tester.tap(find.text('Browse programme'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('programme-format:Workshop')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filter (1)'), findsOneWidget);
    expect(find.byKey(const Key('programme-filter-panel')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Today and More open the same organiser updates screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _start(tester, _MemoryStore());
    await tester.tap(find.byTooltip('Event updates'));
    await tester.pumpAndSettle();
    expect(
      find.text('This app can’t receive organiser updates yet.'),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
    await tester.pumpAndSettle();
    final updates = find.text('Event updates');
    await tester.ensureVisible(updates);
    await tester.tap(updates.hitTestable());
    await tester.pumpAndSettle();
    expect(
      find.text('This app can’t receive organiser updates yet.'),
      findsOneWidget,
    );
  });

  testWidgets('theme and colour-blind settings survive an app restart', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = _MemoryPreferences();
    Future<void> start() async {
      await tester.pumpWidget(
        ConferenceApp(
          store: _MemoryStore(),
          preferencesStore: prefs,
          backend: _ProgrammeBackend(),
        ),
      );
      await tester.pumpAndSettle();
    }

    await start();
    await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
    await tester.pumpAndSettle();
    final settings = find.byKey(const Key('info-settings'));
    await tester.scrollUntilVisible(
      settings,
      220,
      scrollable: find.descendant(
        of: find.byKey(const PageStorageKey('info')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(settings.hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Colour-blind mode'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Theme'))).brightness,
      Brightness.dark,
    );
    expect(prefs.value.colourBlind, isTrue);
    await tester.pumpWidget(const SizedBox());
    await start();
    expect(
      Theme.of(tester.element(find.text('Browse programme'))).brightness,
      Brightness.dark,
    );
  });

  testWidgets(
    'More opens Contacts with camera scanning instead of pasted text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final contacts = _MemoryContacts();
      await tester.pumpWidget(
        ConferenceApp(
          store: _MemoryStore(),
          contactsStore: contacts,
          backend: _ProgrammeBackend(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'My KP'));
      await tester.pumpAndSettle();
      expect(find.text('Contacts').hitTestable(), findsNothing);
      expect(find.text('Share my contact').hitTestable(), findsNothing);
      await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
      await tester.pumpAndSettle();
      final savedContacts = find.text('Contacts');
      await tester.ensureVisible(savedContacts);
      await tester.tap(savedContacts.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Scan QR code'), findsOneWidget);
      expect(find.text('Import a contact card'), findsNothing);
      expect(contacts.entries, isEmpty);
    },
  );

  testWidgets('main navigation fits a narrow device at large text size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 690));
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _launch(tester, _MemoryStore());

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    expect(find.text('More').hitTestable(), findsWidgets);
    final credit = find.text('Developed by Mads Heimdal Thy · Not A Hero.');
    final guideScroll = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    expect(find.text('About Knudepunkt'), findsNothing);
    final settings = find.byKey(const Key('info-settings'));
    await tester.scrollUntilVisible(settings, 140, scrollable: guideScroll);
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    final about = find.text('About Knudepunkt');
    await tester.scrollUntilVisible(
      about,
      140,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(about);
    await tester.pumpAndSettle();
    expect(credit, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _start(WidgetTester tester, SavedActivitiesStore store) async {
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await _launch(tester, store);
}

Future<void> _launch(WidgetTester tester, SavedActivitiesStore store) async {
  await tester.pumpWidget(
    ConferenceApp(store: store, backend: _ProgrammeBackend()),
  );
  await tester.pumpAndSettle();
}

class _ProgrammeBackend implements ConferenceApi {
  @override
  String get programmeSource => 'https://example.test';

  ProgrammeItem _item(int id, String title, String format, String room) =>
      ProgrammeItem.fromJson({
        'id': id,
        'name': title,
        'description': 'A test-only programme entry.',
        'area': {'name': 'Design'},
        'format': {'name': format},
        'sessions': [
          {
            'start': '2027-03-04T10:00:00+01:00',
            'stop': '2027-03-04T11:00:00+01:00',
            'location': room,
          },
        ],
      });

  @override
  Future<List<ProgrammeItem>> loadProgramme() async => [
    _item(1, 'Designing hopeful worlds', 'Presentation', 'Room A'),
    _item(2, 'Making space for newcomers', 'Workshop', 'Room B'),
  ];

  @override
  Future<MyKp?> loadAccount() async => null;
  @override
  Future<MyKp> signIn(String email, String password) =>
      throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  void close() {}
}

class _CountingProgrammeBackend extends _ProgrammeBackend {
  int fetches = 0;
  bool fail = false;

  @override
  Future<List<ProgrammeItem>> loadProgramme() async {
    fetches++;
    if (fail) throw StateError('test connection failed');
    return super.loadProgramme();
  }
}

class _MemoryContacts implements SavedContactsStore {
  List<SavedContact> entries = [];

  @override
  Future<List<SavedContact>> read() async => List.of(entries);

  @override
  Future<void> write(List<SavedContact> contacts) async =>
      entries = List.of(contacts);
}

class _MemoryPreferences implements AppPreferencesStore {
  AppPreferences value = const AppPreferences();

  @override
  Future<AppPreferences> read() async => value;

  @override
  Future<void> write(AppPreferences preferences) async => value = preferences;
}

class _MemoryStore implements SavedActivitiesStore {
  Set<String> _saved = {};

  @override
  Future<Set<String>> read() async => Set.of(_saved);

  @override
  Future<void> write(Set<String> ids) async => _saved = Set.of(ids);
}
