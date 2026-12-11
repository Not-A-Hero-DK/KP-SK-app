import 'package:timezone/data/latest_all.dart' as tzdb;
import 'package:timezone/timezone.dart' as tz;

const kp27EventOffset = Duration(hours: 1);
const kp27EventTimeZone = 'Europe/Copenhagen';

bool _initialized = false;

tz.Location _location(String name) {
  if (!_initialized) {
    tzdb.initializeTimeZones();
    _initialized = true;
  }
  return tz.getLocation(name);
}

/// Dates returned here are clock fields, not alternative instants.
DateTime conferenceWallTime(DateTime instant, String zoneName) {
  final zone = _location(zoneName);
  return instant.toUtc().add(
    zone.timeZone(instant.millisecondsSinceEpoch).offset,
  );
}

DateTime kpWallTimeToInstant(DateTime wall) {
  final zoned = tz.TZDateTime(
    _location(kp27EventTimeZone),
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
    wall.millisecond,
    wall.microsecond,
  );
  return DateTime.fromMicrosecondsSinceEpoch(
    zoned.microsecondsSinceEpoch,
    isUtc: true,
  );
}
