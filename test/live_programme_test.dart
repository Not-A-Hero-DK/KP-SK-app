import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/conference_api.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'publication keeps programme browsing available and unlocks timetable',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final backend = _PublicationBackend();
      await tester.pumpWidget(
        ConferenceApp(store: _Favourites(), backend: backend),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
      await tester.pumpAndSettle();

      expect(
        find.text('The schedule has not been published yet.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('programme-view-menu')), findsNothing);
      expect(find.byKey(const Key('programme-day-filter')), findsNothing);
      expect(find.text('Programme entry'), findsOneWidget);
      await tester.tap(find.byTooltip('Save Programme entry'));
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Remove Programme entry from saved activities'),
        findsOneWidget,
      );

      backend.schedulePublished = true;
      await tester.tap(find.byTooltip('Refresh program'));
      await tester.pumpAndSettle();
      expect(
        find.text('The schedule has not been published yet.'),
        findsNothing,
      );
      expect(
        find.text('No session times or rooms have been published.'),
        findsOneWidget,
      );

      backend.includesSessions = true;
      await tester.tap(find.byTooltip('Refresh program'));
      await tester.pumpAndSettle();
      expect(
        find.text('No session times or rooms have been published.'),
        findsNothing,
      );
      expect(find.byKey(const Key('programme-day-filter')), findsNothing);
      await tester.tap(find.byKey(const Key('programme-filter-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('programme-day-filter')), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'All'), findsOneWidget);
      expect(find.text('THU'), findsOneWidget);
      expect(find.text('SAT'), findsOneWidget);
      expect(find.text('SUN'), findsOneWidget);
      await tester.tap(find.text('FRI'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply filters'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Filter (1)'), findsOneWidget);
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
            of: find.byKey(const PageStorageKey('programme-timetable')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('My cantina'),
        140,
        scrollable: listScroll,
      );
      expect(find.byType(DataTable), findsNothing);
      expect(find.text('My cantina'), findsOneWidget);
      expect(find.text('18:42–22:42'), findsOneWidget);
      final entryButton = find.text('Programme entry');
      await tester.ensureVisible(entryButton);
      await tester.pumpAndSettle();
      expect(entryButton.hitTestable(), findsOneWidget);
      await tester.tap(entryButton);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('18:42–22:42'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((w) => w.data)
            .join(' | '),
      );
      expect(find.text('My cantina'), findsOneWidget);
    },
  );

  testWidgets(
    'switching from attendee to admin clears private participant rows',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final backend = _Backend();
      await tester.pumpWidget(
        ConferenceApp(store: _Favourites(), backend: backend),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'My KP'));
      await tester.pumpAndSettle();

      Future<void> signIn(String email) async {
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          email,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          'fixture',
        );
        await tester.tap(find.byKey(const Key('my-kp-sign-in')));
        await tester.pumpAndSettle();
      }

      await signIn('attendee@example.test');
      expect(find.text('Standard ticket'), findsOneWidget);
      expect(find.text('Book order'), findsOneWidget);
      expect(find.text('Stay and orders'), findsNothing);
      expect(find.text('Approved'), findsNothing);
      expect(find.text('Programme entry'), findsOneWidget);
      expect(find.text('Registered sessions'), findsOneWidget);
      expect(find.text('Registered workshop'), findsOneWidget);
      await tester.tap(find.text('Programme entry'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No published session times'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      await signIn('admin@example.test');
      expect(find.text('Test Admin'), findsOneWidget);
      expect(find.text('Standard ticket'), findsNothing);
      expect(find.text('Book order'), findsNothing);
      expect(find.text('Programme entry'), findsNothing);
      expect(find.text('Registered workshop'), findsNothing);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
      await tester.pumpAndSettle();
      expect(find.text('Programme entry'), findsOneWidget);
    },
  );

  testWidgets('live programme favourites remain available after signing out', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final backend = _Backend();
    await tester.pumpWidget(
      ConferenceApp(store: _Favourites(), backend: backend),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    expect(find.text('Programme entry'), findsOneWidget);
    expect(find.textContaining('No published session times'), findsOneWidget);
    expect(find.text('Preview programme · Example activities'), findsNothing);
    expect(find.text('Scheduled entry'), findsNWidgets(2));
    await tester.tap(find.text('Scheduled entry').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('14:00–15:00'), findsOneWidget);
    expect(find.textContaining('16:00–17:00'), findsOneWidget);
    expect(find.text('Room A'), findsOneWidget);
    expect(find.text('Room B'), findsOneWidget);
    expect(find.text('Event local time'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save Programme entry'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'My KP'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'test@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'test-password',
    );
    await tester.tap(find.byKey(const Key('my-kp-sign-in')));
    await tester.pumpAndSettle();
    expect(backend.signedIn, isTrue);
    expect(find.text('My draft'), findsOneWidget);
    expect(find.textContaining('Pending approval'), findsOneWidget);
    expect(find.text('Standard ticket'), findsOneWidget);
    expect(find.text('Book order'), findsOneWidget);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(backend.signedIn, isFalse);
    expect(find.text('My draft'), findsNothing);
    expect(find.text('Standard ticket'), findsNothing);
    expect(find.text('Book order'), findsNothing);

    expect(find.text('My Schedule (1 saved)'), findsNothing);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Schedule (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Programme entry'), findsOneWidget);
    await tester.tap(
      find.byTooltip('Remove Programme entry from saved activities'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Programme entry'), findsNothing);
    expect(find.textContaining('No saved activities match'), findsOneWidget);
  });
}

class _Backend implements ConferenceApi {
  static const _entry = {
    'id': 42,
    'name': 'Programme entry',
    'description': 'A public description.',
    'area': {'name': 'Workshops', 'slug': null},
    'format': {'name': 'Workshop', 'slug': 'workshop'},
  };

  bool signedIn = false;
  MyKp? _currentAccount;

  @override
  String get programmeSource => 'https://example.test';

  @override
  Future<List<ProgrammeItem>> loadProgramme() async => [
    ProgrammeItem.fromJson({..._entry, 'sessions': []}),
    ProgrammeItem.fromJson({
      ..._entry,
      'id': 44,
      'name': 'Scheduled entry',
      'sessions': [
        {
          'id': 104,
          'start': '2027-03-26T14:00:00+01:00',
          'stop': '2027-03-26T15:00:00+01:00',
          'location': 'Room A',
        },
        {
          'id': 105,
          'start': '2027-03-28T16:00:00+02:00',
          'stop': '2027-03-28T17:00:00+02:00',
          'location': 'Room B',
        },
      ],
    }),
  ];

  @override
  Future<MyKp?> loadAccount() async => signedIn ? _currentAccount : null;

  @override
  Future<MyKp> signIn(String email, String password) async {
    signedIn = true;
    return _currentAccount = switch (email) {
      'admin@example.test' => _adminView,
      'attendee@example.test' => _attendeeView,
      _ => _account,
    };
  }

  static final _account = MyKp.fromJson({
    'profile': {
      'email': 'test@example.com',
      'first_name': 'Test',
      'last_name': 'Participant',
      'nickname': null,
    },
    'programme_items': [
      {..._entry, 'id': 43, 'name': 'My draft', 'approved': false},
    ],
    'tickets': [
      {'name': 'Standard ticket', 'participant_name': 'Test Participant'},
    ],
    'addons': [
      {'name': 'Book order', 'participant_name': null},
    ],
  });

  static final _adminView = MyKp.fromJson({
    'profile': {
      'email': 'admin@example.test',
      'first_name': 'Test',
      'last_name': 'Admin',
    },
    'programme_items': [],
    'tickets': [],
    'addons': [],
  });

  static final _attendeeView = MyKp.fromJson({
    'profile': {
      'email': 'attendee@example.test',
      'first_name': 'Test',
      'last_name': 'Attendee',
    },
    'programme_items': [_entry],
    'scheduled_activities': [
      {
        ..._entry,
        'id': 52,
        'name': 'Registered workshop',
        'sessions': [
          {
            'start': '2027-03-05T13:00:00+01:00',
            'stop': '2027-03-05T14:00:00+01:00',
            'location': 'Registered room',
          },
        ],
      },
    ],
    'tickets': [
      {'name': 'Standard ticket'},
    ],
    'addons': [
      {'name': 'Book order'},
    ],
  });

  @override
  Future<void> signOut() async {
    signedIn = false;
    _currentAccount = null;
  }

  @override
  void close() {}
}

class _PublicationBackend extends _Backend implements ProgrammePublicationApi {
  @override
  bool? schedulePublished = false;
  bool includesSessions = false;

  @override
  Future<List<ProgrammeItem>> loadProgramme() async => [
    ProgrammeItem.fromJson({
      ..._Backend._entry,
      'sessions': [
        if (schedulePublished == true && includesSessions)
          {
            'id': 1,
            'start': '2027-03-05T18:42:11+01:00',
            'stop': '2027-03-05T22:42:18+01:00',
            'location': 'My cantina',
          },
      ],
    }),
  ];
}

class _Favourites implements SavedActivitiesStore {
  Set<String> _ids = {};

  @override
  Future<Set<String>> read() async => Set.of(_ids);

  @override
  Future<void> write(Set<String> ids) async => _ids = Set.of(ids);
}
