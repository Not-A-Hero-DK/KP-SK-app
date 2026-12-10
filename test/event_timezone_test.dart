import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/calendar/calendar_event.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/programme/programme_session_status.dart';
import 'package:timezone/data/latest_all.dart' as tzdb;
import 'package:timezone/timezone.dart' as tz;

void main() {
  test('UTC, CET, US-offset and zone-less MyKP timestamps agree', () {
    final sessions =
        [
              ('2027-03-04T22:45:00Z', '2027-03-04T23:30:00Z'),
              ('2027-03-04T23:45:00+01:00', '2027-03-05T00:30:00+01:00'),
              ('2027-03-04T15:45:00-07:00', '2027-03-04T16:30:00-07:00'),
              ('2027-03-04T23:45:00', '2027-03-05T00:30:00'),
            ]
            .map(
              (value) => ProgrammeSession.fromJson({
                'start': value.$1,
                'stop': value.$2,
                'location': 'Bridge',
              }),
            )
            .toList();

    final edition = ConferenceEdition.kp2027;
    tzdb.initializeTimeZones();
    final deviceTime = tz.TZDateTime(
      tz.getLocation('America/Denver'),
      2027,
      3,
      4,
      16,
      5,
    );
    expect(edition.eventTime(deviceTime), DateTime.utc(2027, 3, 5, 0, 5));
    final activity = Activity.fromProgrammeItem(
      ProgrammeItem.fromJson({
        'id': 42,
        'name': 'Late session',
        'description': 'Details',
        'area': {'name': 'Navigation'},
        'format': {'name': 'LARP'},
        'sessions': [],
      }),
      'test',
    );
    for (final session in sessions) {
      expect(session.start, DateTime.utc(2027, 3, 4, 22, 45));
      expect(session.end, DateTime.utc(2027, 3, 4, 23, 30));
      expect(
        edition.eventTime(session.start),
        DateTime.utc(2027, 3, 4, 23, 45),
      );
      expect(edition.eventTime(session.end), DateTime.utc(2027, 3, 5, 0, 30));
      expect(
        programmeSessionStatus(session, deviceTime),
        ProgrammeSessionStatus.inProgress,
      );
      final restored = ProgrammeSession.fromJson(session.toPublicJson());
      expect(restored.start, session.start);
      expect(restored.end, session.end);
      final event = CalendarEvent.fromSession(activity, session);
      expect(event.eventLocalStart, DateTime.utc(2027, 3, 4, 23, 45));
      expect(event.eventLocalEnd, DateTime.utc(2027, 3, 5, 0, 30));
      expect(buildCalendarFile([event]), contains('DTSTART:20270304T224500Z'));
    }
  });
}
