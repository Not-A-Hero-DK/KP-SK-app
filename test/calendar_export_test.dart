import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/calendar/calendar_event.dart';
import 'package:kp_sk_app/features/calendar/calendar_export.dart';
import 'package:kp_sk_app/features/calendar/calendar_schedule_review.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

const _channel = MethodChannel('kp_sk/calendar');

void main() {
  test('portable file has distinct UIDs and sorts valid sessions in UTC', () {
    final events = calendarEvents([
      _item(),
      _item(),
      _item(withSessions: false),
    ]);
    expect(events.length, 2);
    expect(events.map((event) => event.uid).toSet().length, 2);
    expect(events.first.start.toIso8601String(), '2027-03-04T20:30:00.000Z');
    expect(
      calendarEvents([_item()]).map((event) => event.uid),
      events.map((event) => event.uid),
    );

    final file = buildCalendarFile(events, stamp: DateTime.utc(2027, 3, 1));
    expect(file.endsWith('END:VCALENDAR\r\n'), isTrue);
    expect(
      file.split('\r\n').every((line) => utf8.encode(line).length <= 75),
      isTrue,
    );
    final unfolded = file.replaceAll('\r\n ', '');
    expect(unfolded, contains('DTSTAMP:20270301T000000Z'));
    expect(unfolded, contains('DTSTART:20270304T203000Z'));
    expect(unfolded, contains('DTEND:20270304T213000Z'));
    expect(unfolded, contains(r'LOCATION:Hall\; α\, β\\γ'));
    expect(unfolded, contains(r'\nBEGIN:VEVENT'));
    expect('\r\nBEGIN:VEVENT\r\n'.allMatches(unfolded).length, 2);
    expect(unfolded, contains(List.filled(50, '🌐').join()));
  });

  testWidgets('a single session opens native calendar with the selected time', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

    await _mount(
      tester,
      CalendarExportButton(activity: _item(singleSession: true)),
    );
    await tester.tap(find.byType(CalendarExportButton));
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method), ['compose']);
    expect(
      calls.single.arguments['start'],
      DateTime.utc(2027, 3, 4, 20, 30).millisecondsSinceEpoch,
    );
  });

  testWidgets(
    'multiple sessions offer original times and rooms before handoff',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

      await _mount(tester, CalendarExportButton(activity: _item()));
      await tester.tap(find.byType(CalendarExportButton));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(find.textContaining('21:30 – 22:30'), findsOneWidget);
      expect(find.textContaining('12:30 – 13:30'), findsOneWidget);
      expect(find.text('Malformed'), findsNothing);
      final confirm = find.byType(FilledButton);
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.tap(find.textContaining('Room B'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['compose']);
      expect(
        calls.single.arguments['start'],
        DateTime.utc(2027, 3, 5, 11, 30).millisecondsSinceEpoch,
      );
    },
  );

  testWidgets(
    'a repeated event row directly opens only its chosen occurrence',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
      final item = _item();
      final selected = item.sessions.singleWhere((s) => s.location == 'Room B');
      await _mount(
        tester,
        CalendarExportButton(activity: item, session: selected),
      );
      await tester.tap(find.text('Add to calendar'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(calls.map((call) => call.method), ['compose']);
      expect(
        calls.single.arguments['start'],
        selected.start.millisecondsSinceEpoch,
      );
    },
  );

  testWidgets('activity add-all shows only for several valid sessions', (
    tester,
  ) async {
    await _mount(
      tester,
      CalendarProgrammeTile(
        activities: [_item(singleSession: true)],
        sessionGroup: true,
      ),
    );
    expect(find.text('Add all to calendar'), findsNothing);
    await _mount(
      tester,
      CalendarProgrammeTile(activities: [_item()], sessionGroup: true),
    );
    await tester.tap(find.text('Add all to calendar'));
    await tester.pumpAndSettle();
    expect(find.text('Export 2 scheduled sessions?'), findsOneWidget);
  });

  testWidgets(
    'bulk exports only the selected occurrence to the chosen calendar',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'calendars' => [
            {'id': '19', 'label': 'Work Calendar'},
            {'id': '42', 'label': 'Personal Calendar'},
          ],
          'addAll' => 1,
          _ => null,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

      await _mount(
        tester,
        CalendarProgrammeTile(
          activities: [_item(), _item(), _item(approved: false)],
        ),
      );
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(find.text('2 of 2 selected'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      expect(find.text('Unapproved session'), findsNothing);
      expect(find.textContaining('Malformed'), findsNothing);
      expect(find.text('Thursday, March 4'), findsOneWidget);
      expect(find.text('Friday, March 5'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(calls, isEmpty);
      await tester.tap(find.textContaining('Hall;'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 2 selected'), findsOneWidget);
      await tester.tap(find.byKey(const Key('calendar-review-export')));
      await tester.pumpAndSettle();
      expect(find.text('Export 1 scheduled sessions?'), findsOneWidget);
      expect(calls, isEmpty);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 of 2 selected'), findsOneWidget);
      expect(calls, isEmpty);
      await tester.tap(find.byKey(const Key('calendar-review-export')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add to calendar'));
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['calendars']);
      await tester.tap(find.text('Personal Calendar'));
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['calendars', 'addAll']);
      expect(calls.last.arguments['calendarId'], '42');
      final events = calls.last.arguments['events'] as List<Object?>;
      expect(events, hasLength(1));
      expect((events.single as Map)['location'], 'Room B');
      expect(
        (events.single as Map)['start'],
        DateTime.utc(2027, 3, 5, 11, 30).millisecondsSinceEpoch,
      );
      expect(find.text('Sessions added: 1.'), findsOneWidget);
      expect(find.byType(CalendarScheduleReview), findsNothing);
    },
  );

  testWidgets(
    'refusing calendar access offers a file without an automatic share',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return call.method == 'calendars' ? [] : true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

      await _mount(tester, CalendarProgrammeTile(activities: [_item()]));
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      final room = find.textContaining('Room B');
      await tester.ensureVisible(room);
      await tester.pumpAndSettle();
      await tester.tap(room);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendar-review-export')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add to calendar'));
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['calendars']);
      await tester.tap(
        find.widgetWithText(FilledButton, 'Export calendar file'),
      );
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['calendars', 'shareFile']);
      final contents = calls.last.arguments as String;
      expect(contents, startsWith('BEGIN:VCALENDAR\r\n'));
      expect(contents, contains('DTSTART:20270304T203000Z'));
      expect(contents, isNot(contains('DTSTART:20270305T113000Z')));
      expect('\r\nBEGIN:VEVENT\r\n'.allMatches(contents), hasLength(1));
    },
  );

  testWidgets(
    'the dark 320px review keeps dates, long labels and zero selection usable',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const title =
          'A longer event title that must wrap without hiding the checkbox';
      final overnight = Activity.fromProgrammeItem(
        ProgrammeItem.fromJson({
          'id': 42,
          'name': title,
          'description': 'A valid session.',
          'area': {'name': 'Engineering'},
          'format': {'name': 'Workshop'},
          'sessions': [
            {
              'start': '2027-03-05T00:15:00+01:00',
              'stop': '2027-03-05T01:15:00+01:00',
              'location': 'Late room',
            },
          ],
        }),
        'https://example.test',
      );
      await _mount(
        tester,
        CalendarProgrammeTile(activities: [overnight]),
        textScale: 2,
        dark: true,
      );
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(find.text('1 of 1 selected'), findsOneWidget);
      final scroll = find.descendant(
        of: find.byType(CalendarScheduleReview),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text(title),
        160,
        scrollable: scroll,
      );
      expect(find.text('Friday, March 5'), findsOneWidget);
      expect(find.text('Thursday, March 4'), findsNothing);
      expect(find.text('00:15 – 01:15\nLate room'), findsOneWidget);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      final action = find.byKey(const Key('calendar-review-export'));
      expect(tester.widget<FilledButton>(action).onPressed, isNotNull);
      await tester.ensureVisible(find.text(title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.text('0 of 1 selected'), findsOneWidget);
      expect(tester.widget<FilledButton>(action).onPressed, isNull);
      await tester.scrollUntilVisible(
        find.byKey(const Key('calendar-review-select-all')),
        -160,
        scrollable: scroll,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendar-review-select-all')));
      await tester.pumpAndSettle();
      expect(find.text('1 of 1 selected'), findsOneWidget);
      await tester.tap(find.byKey(const Key('calendar-review-clear-all')));
      await tester.pumpAndSettle();
      expect(find.text('0 of 1 selected'), findsOneWidget);
      await tester.tap(find.byKey(const Key('calendar-review-cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarScheduleReview), findsNothing);
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(find.text('1 of 1 selected'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _mount(
  WidgetTester tester,
  Widget content, {
  double textScale = 1,
  bool dark = false,
}) => tester.pumpWidget(
  MaterialApp(
    theme: dark ? ThemeData.dark() : ThemeData.light(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(body: Center(child: content)),
  ),
);

Activity _item({
  bool withSessions = true,
  bool singleSession = false,
  bool approved = true,
}) => Activity.fromProgrammeItem(
  ProgrammeItem.fromJson({
    'id': approved ? 42 : 91,
    'name': approved ? 'A real session' : 'Unapproved session',
    'approved': approved,
    'description': 'Line one\r\nBEGIN:VEVENT\r${List.filled(50, '🌐').join()}',
    'area': {'name': 'Engineering'},
    'format': {'name': 'Workshop'},
    'sessions': [
      if (withSessions) ...[
        if (!singleSession)
          {
            'start': '2027-03-05T12:30:00+01:00',
            'stop': '2027-03-05T13:30:00+01:00',
            'location': 'Room B',
          },
        {
          'start': '2027-03-04T21:30:00+01:00',
          'stop': '2027-03-04T22:30:00+01:00',
          'location': r'Hall; α, β\γ',
        },
        {
          'start': '2027-03-04T19:00:00+01:00',
          'stop': '2027-03-04T18:00:00+01:00',
          'location': 'Malformed',
        },
      ],
    ],
  }),
  'https://example.test',
);
