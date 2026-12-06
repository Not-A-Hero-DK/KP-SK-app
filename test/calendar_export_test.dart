import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/calendar/calendar_event.dart';
import 'package:kp_sk_app/features/calendar/calendar_export.dart';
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

  testWidgets('bulk asks first and exports only to the selected calendar', (
    tester,
  ) async {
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
        'addAll' => 2,
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

    await _mount(tester, CalendarProgrammeTile(activities: [_item()]));
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.text('Export 2 scheduled sessions?'), findsOneWidget);
    expect(calls, isEmpty);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method), ['calendars']);
    await tester.tap(find.text('Personal Calendar'));
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method), ['calendars', 'addAll']);
    expect(calls.last.arguments['calendarId'], '42');
    expect(calls.last.arguments['events'], hasLength(2));
    expect(find.text('Sessions added: 2.'), findsOneWidget);
  });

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
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['calendars']);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['calendars', 'shareFile']);
      expect(calls.last.arguments, startsWith('BEGIN:VCALENDAR\r\n'));
    },
  );
}

Future<void> _mount(WidgetTester tester, Widget content) => tester.pumpWidget(
  MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: Center(child: content)),
  ),
);

Activity _item({bool withSessions = true, bool singleSession = false}) =>
    Activity.fromProgrammeItem(
      ProgrammeItem.fromJson({
        'id': 42,
        'name': 'A real session',
        'description':
            'Line one\r\nBEGIN:VEVENT\r${List.filled(50, '🌐').join()}',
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
