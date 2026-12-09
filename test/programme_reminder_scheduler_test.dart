import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/reminders/programme_reminder_scheduler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2027, 3, 5, 10);
  const channel = 'Program reminders';

  Future<void> sync(
    ProgrammeReminderScheduler scheduler,
    ProgrammeController controller, {
    int? lead = 30,
    List<ProgrammeItem>? registered,
  }) => scheduler.sync(
    controller: controller,
    registered: registered,
    leadMinutes: lead,
    body: (time, room) => 'Starts at ${time.hour}:${time.minute} in $room',
    noRoom: 'Room not announced',
    channel: channel,
  );

  test('lead choices use five-minute increments then broader options', () {
    expect(programmeReminderLeadChoices, [
      5,
      10,
      15,
      20,
      25,
      30,
      45,
      60,
      90,
      120,
    ]);
  });

  test(
    'schedules saved, valid future occurrences in UTC, formats event time',
    () async {
      final driver = _MemoryDriver();
      final selected = _event(1, hours: [10, 12, 14]);
      final unselected = _event(2, hours: [13]);
      final invalid = _event(3, hours: [13], approved: false);
      final zeroLength = _event(4, hours: [14], zeroLength: true);
      final untimed = _event(5, hours: []);
      final controller = _controller(
        [selected, unselected, invalid, zeroLength, untimed],
        {1, 3, 4, 5},
      );
      addTearDown(controller.dispose);
      final scheduler = ProgrammeReminderScheduler(
        driver: driver,
        now: () => now,
      );

      await sync(scheduler, controller);

      expect(driver.permissionRequests, 0);
      expect(driver.active.values.map((r) => r.title), ['Event 1', 'Event 1']);
      expect(driver.active.values.map((r) => r.at), [
        DateTime.utc(2027, 3, 5, 10, 30),
        DateTime.utc(2027, 3, 5, 12, 30),
      ]);
      expect(driver.active.values.first.body, 'Starts at 12:0 in Room 1');
      expect(driver.active.values.first.channel, channel);
      await sync(scheduler, controller);
      expect(
        driver.schedules,
        2,
        reason: 'repeat sync should not rewrite unchanged alarms',
      );
    },
  );

  test('deduplicates registrations with stars and keeps them without network until known', () async {
    final driver = _MemoryDriver();
    final shared = _event(1, hours: [13]);
    final accountOnly = _event(2, hours: [14]);
    final controller = _controller([shared, accountOnly], {1});
    addTearDown(controller.dispose);
    final scheduler = ProgrammeReminderScheduler(
      driver: driver,
      now: () => now,
    );
    await sync(scheduler, controller, registered: [shared, accountOnly]);

    expect(driver.active.values.map((r) => r.title).toSet(), {
      'Event 1',
      'Event 2',
    });

    // A cold start without network can still use the already pending OS alarm.
    final reopened = ProgrammeReminderScheduler(driver: driver, now: () => now);
    await sync(reopened, controller);
    expect(driver.active.length, 2);

    await sync(reopened, controller, registered: []);
    expect(driver.active.values.single.title, 'Event 1');
    await controller.toggle(controller.activities.first);
    await sync(reopened, controller, registered: []);
    expect(driver.active, isEmpty);
  });

  test(
    'refresh and lead-time change replace the old alarm, off cancels only ours',
    () async {
      final driver = _MemoryDriver();
      final first = _event(1, hours: [13]);
      final changed = _event(1, hours: [14], room: '');
      var feed = [first];
      final controller = _controller(feed, {
        1,
      }, refresh: () async => feed.map(_activity).toList());
      addTearDown(controller.dispose);
      final scheduler = ProgrammeReminderScheduler(
        driver: driver,
        now: () => now,
      );
      await sync(scheduler, controller);

      final original = driver.active.values.single;
      await sync(scheduler, controller, lead: 15);
      expect(driver.active.keys.single, original.id);
      expect(driver.active.values.single.at, DateTime.utc(2027, 3, 5, 11, 45));

      feed = [changed];
      await controller.refresh();
      await sync(scheduler, controller, lead: 15);
      expect(driver.cancelled, contains(original.id));
      expect(driver.active.values.single.body, contains('Room not announced'));

      await sync(scheduler, controller, lead: null);
      expect(driver.active, isEmpty);
      expect(driver.cancelled, isNot(contains(_MemoryDriver.unrelatedId)));
    },
  );

  test('not published clears alarms; installed app never requests permission by itself', () async {
    final driver = _MemoryDriver();
    final selected = _event(1, hours: [13]);
    bool? published;
    final controller = _controller(
      [selected],
      {1},
      publication: () => published,
    );
    addTearDown(controller.dispose);
    final scheduler = ProgrammeReminderScheduler(
      driver: driver,
      now: () => now,
    );
    driver.allowed = false;
    await sync(scheduler, controller);
    expect(driver.active, isEmpty);
    expect(driver.permissionRequests, 0);
    expect(await scheduler.requestPermission(), isTrue);
    expect(driver.permissionRequests, 1);
    expect(await scheduler.requestPermission(), isTrue);
    expect(driver.permissionRequests, 1);
    await sync(scheduler, controller);
    expect(driver.active, hasLength(1));

    published = false;
    await sync(scheduler, controller, registered: [selected]);
    expect(driver.active, isEmpty);
  });

  test('Android driver schedules through the OS without prompting', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const bridge = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(bridge, (call) async {
      calls.add(call);
      return switch (call.method) {
        'initialize' || 'areNotificationsEnabled' => true,
        'pendingNotificationRequests' => <Object>[],
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(bridge, null));
    final scheduler = ProgrammeReminderScheduler(
      now: () => DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );
    final date = DateTime.now().toUtc().add(const Duration(days: 1));
    final selected = ProgrammeItem.fromJson({
      'id': 42,
      'name': 'Tomorrow',
      'description': 'fixture',
      'area': {'name': 'Theory'},
      'format': {'name': 'Workshop'},
      'sessions': [
        {
          'start': date.toIso8601String(),
          'stop': date.add(const Duration(hours: 1)).toIso8601String(),
          'location': 'Room B',
        },
      ],
    });
    final controller = _controller([selected], {42});
    addTearDown(controller.dispose);

    await sync(scheduler, controller);

    final schedule = calls.singleWhere(
      (call) => call.method == 'zonedSchedule',
    );
    expect(schedule.arguments['timeZoneName'], 'Etc/UTC');
    expect(schedule.arguments['title'], 'Tomorrow');
    expect(schedule.arguments['body'], contains('Room B'));
    expect(
      calls.map((call) => call.method),
      isNot(contains('requestNotificationsPermission')),
    );
  });

  test('schedules at most the earliest 48 upcoming alarms', () async {
    final driver = _MemoryDriver();
    final events = [
      for (var n = 1; n <= 60; n++) _event(n, hours: [13], day: n),
    ];
    final controller = _controller(events.reversed, {
      for (final e in events) e.id,
    });
    addTearDown(controller.dispose);
    final scheduler = ProgrammeReminderScheduler(
      driver: driver,
      now: () => now,
    );

    await sync(scheduler, controller);
    // March 1–5 entries are already past except March 5 at 13:00 local.
    expect(driver.active, hasLength(48));
    expect(driver.active.values.first.title, 'Event 5');
    expect(driver.active.values.last.title, 'Event 52');
  });
}

ProgrammeController _controller(
  Iterable<ProgrammeItem> items,
  Set<int> stars, {
  Future<List<Activity>> Function()? refresh,
  bool? Function()? publication,
}) => ProgrammeController(
  items.map(_activity).toList(),
  _MemoryStore(),
  {for (final id in stars) 'test#$id'},
  refreshProgramme: refresh,
  publicationStatus: publication,
);

Activity _activity(ProgrammeItem item) =>
    Activity.fromProgrammeItem(item, 'test');

ProgrammeItem _event(
  int id, {
  required List<int> hours,
  bool approved = true,
  bool zeroLength = false,
  String? room,
  int day = 5,
}) {
  String local(int h) {
    final dt = DateTime.utc(2027, 3, day, h);
    final stamp = dt.toIso8601String();
    return '${stamp.substring(0, 19)}+01:00';
  }

  return ProgrammeItem.fromJson({
    'id': id,
    'name': 'Event $id',
    'description': 'test',
    'area': {'name': 'Theory'},
    'format': {'name': 'Talk'},
    'approved': approved,
    'sessions': [
      for (final hour in hours)
        {
          'start': local(hour),
          'stop': local(hour + (zeroLength ? 0 : 1)),
          'location': room ?? 'Room $id',
        },
    ],
  });
}

class _MemoryStore implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => {};

  @override
  Future<void> write(Set<String> ids) async {}
}

class _MemoryDriver implements ProgrammeReminderDriver {
  static const unrelatedId = 999;
  final active = <int, PlannedProgrammeReminder>{};
  final cancelled = <int>[];
  int permissionRequests = 0;
  int schedules = 0;
  bool allowed = true;

  @override
  bool get supported => true;

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  Future<bool> reminderChannelEnabled() async => true;

  @override
  Future<bool> openSettings({required bool remindersOnly}) async => false;

  @override
  Future<void> showTest({
    required int id,
    required String title,
    required String body,
    required String channel,
  }) async {}

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return allowed = true;
  }

  @override
  Future<List<PendingProgrammeReminder>> pending() async => [
    const PendingProgrammeReminder(unrelatedId, 'unrelated'),
    for (final reminder in active.values)
      PendingProgrammeReminder(reminder.id, reminder.payload),
  ];

  @override
  Future<void> put(PlannedProgrammeReminder reminder) async {
    schedules++;
    active[reminder.id] = reminder;
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    active.remove(id);
  }
}
