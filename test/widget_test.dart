import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/conference_api.dart';
import 'package:kp_sk_app/features/contacts/contact_share_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';

void main() {
  testWidgets('the app launches in English on a Danish device', (tester) async {
    tester.platformDispatcher.localesTestValue = [const Locale('da', 'DK')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await _start(tester, _MemoryStore());

    final browse = find.text('Browse programme');
    expect(browse, findsOneWidget);
    expect(Localizations.localeOf(tester.element(browse)), const Locale('en'));
  });

  testWidgets('browse the programme from the API and search by room', (
    tester,
  ) async {
    await _start(tester, _MemoryStore());
    expect(find.text('Knudepunkt 2027'), findsOneWidget);
    await tester.tap(find.text('Browse programme'));
    await tester.pumpAndSettle();
    expect(find.text('Designing hopeful worlds'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(5));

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
    await tester.tap(find.widgetWithText(NavigationDestination, 'My KP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My schedule (2 saved)'));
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
    await tester.tap(find.widgetWithText(ChoiceChip, 'By room'));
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
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'By room'))
          .selected,
      isTrue,
    );
  });

  testWidgets(
    'room timetable shows a date and room values without layout errors',
    (tester) async {
      await _start(tester, _MemoryStore());
      await tester.tap(find.text('Browse programme'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Timetable'));
      await tester.pumpAndSettle();
      final listScroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byType(DataTable),
        140,
        scrollable: listScroll,
      );
      expect(find.textContaining('Room timetable'), findsOneWidget);
      expect(find.byType(DataTable), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('filter sheet applies selected categories on confirmation', (
    tester,
  ) async {
    await _start(tester, _MemoryStore());
    await tester.tap(find.text('Browse programme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filter programme'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Workshop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.text('Filters (1)'), findsOneWidget);
    expect(find.byType(FilterChip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guide search filters offline content and can be cleared', (
    tester,
  ) async {
    await _start(tester, _MemoryStore());
    await tester.tap(find.widgetWithText(NavigationDestination, 'Info'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'sportscenter');
    await tester.pumpAndSettle();
    expect(find.text('Venue & room maps'), findsOneWidget);
    expect(find.text('What works offline'), findsNothing);
    await tester.tap(find.byTooltip('Clear guide search'));
    await tester.pumpAndSettle();
    expect(find.text('What works offline'), findsOneWidget);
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
    await tester.tap(find.widgetWithText(NavigationDestination, 'Info'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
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
    expect(find.byIcon(Icons.rocket_launch_outlined), findsOneWidget);
  });

  testWidgets('saved contacts can be imported, found and removed', (
    tester,
  ) async {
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
    await tester.tap(find.text('Saved contacts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import a contact card'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Paste vCard text'),
      buildContactVCard('Ada', {ContactField.discord: 'ada_test'}),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save contact'));
    await tester.pumpAndSettle();
    expect(contacts.entries.single.name, 'Ada');
    await tester.enterText(
      find.widgetWithText(TextField, 'Search saved contacts'),
      'ada_test',
    );
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove saved contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove saved contact'));
    await tester.pumpAndSettle();
    expect(contacts.entries, isEmpty);
  });

  testWidgets('main navigation fits a narrow device at large text size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 690));
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _launch(tester, _MemoryStore());

    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Info & Guide').hitTestable(), findsOneWidget);
    final credit = find.text('Developed by Mads Heimdal Thy · Not A Hero.');
    final guideScroll = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(credit, 140, scrollable: guideScroll);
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
