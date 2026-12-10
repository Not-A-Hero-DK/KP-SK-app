import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../app/edition.dart';
import '../backend/api_models.dart';
import '../programme/programme.dart';

/// Public programme content only. Never exports an account or attendee data.
class CalendarEvent {
  CalendarEvent.fromSession(
    Activity activity,
    ProgrammeSession session, {
    DateTime Function(DateTime)? eventLocalTime,
  }) : uid =
           '${sha256.convert(utf8.encode(jsonEncode([activity.id, session.start.toUtc().toIso8601String(), session.location])))}@programme.knud.app',
       title = activity.title,
       description = activity.description,
       location = session.location,
       start = session.start.toUtc(),
       end = session.end.toUtc(),
       eventLocalStart = (eventLocalTime ?? ConferenceEdition.kp2027.eventTime)(
         session.start,
       ),
       eventLocalEnd = (eventLocalTime ?? ConferenceEdition.kp2027.eventTime)(
         session.end,
       );

  final String uid;
  final String title;
  final String description;
  final String location;
  final DateTime start;
  final DateTime end;
  final DateTime eventLocalStart;
  final DateTime eventLocalEnd;

  Map<String, Object> toPlatform() => {
    'title': title,
    'description': description,
    'location': location,
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
  };
}

bool canExportSession(ProgrammeSession session) =>
    session.end.isAfter(session.start);

List<CalendarEvent> calendarEvents(
  Iterable<Activity> activities, {
  DateTime Function(DateTime)? eventLocalTime,
}) {
  final unique = <String, CalendarEvent>{};
  for (final activity in activities) {
    for (final session in activity.sessions.where(canExportSession)) {
      final item = CalendarEvent.fromSession(
        activity,
        session,
        eventLocalTime: eventLocalTime,
      );
      unique.putIfAbsent(item.uid, () => item);
    }
  }
  return unique.values.toList()..sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : a.uid.compareTo(b.uid);
  });
}

/// RFC 5545: UTC times, TEXT escaping, CRLF and UTF-8 octet line folding.
String buildCalendarFile(Iterable<CalendarEvent> events, {DateTime? stamp}) {
  final dtstamp = _date(stamp ?? DateTime.now());
  final lines = [
    'BEGIN:VCALENDAR',
    'PRODID:-//Not A Hero//Knudepunkt Programme//EN',
    'VERSION:2.0',
    'CALSCALE:GREGORIAN',
    for (final event in events) ...[
      'BEGIN:VEVENT',
      'UID:${event.uid}',
      'DTSTAMP:$dtstamp',
      'DTSTART:${_date(event.start)}',
      'DTEND:${_date(event.end)}',
      'SUMMARY:${_escape(event.title)}',
      if (event.location.isNotEmpty) 'LOCATION:${_escape(event.location)}',
      if (event.description.isNotEmpty)
        'DESCRIPTION:${_escape(event.description)}',
      'END:VEVENT',
    ],
    'END:VCALENDAR',
  ];
  return '${lines.map(_fold).join('\r\n')}\r\n';
}

String _date(DateTime value) {
  final utc = value.toUtc();
  String pad(int part) => part.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}${pad(utc.month)}'
      '${pad(utc.day)}T${pad(utc.hour)}${pad(utc.minute)}${pad(utc.second)}Z';
}

String _escape(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll(RegExp(r'\r\n|\n|\r'), r'\n')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), '');

String _fold(String line) {
  if (utf8.encode(line).length <= 75) return line;
  final result = StringBuffer();
  var width = 0;
  for (final rune in line.runes) {
    final size = rune <= 0x7f
        ? 1
        : rune <= 0x7ff
        ? 2
        : rune <= 0xffff
        ? 3
        : 4;
    if (width + size > 75) {
      result.write('\r\n ');
      width = 1;
    }
    result.writeCharCode(rune);
    width += size;
  }
  return result.toString();
}
