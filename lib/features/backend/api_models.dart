import '../../app/kp_event_time.dart';

class ProgrammeCategory {
  ProgrammeCategory.fromJson(Map<String, dynamic> json)
    : name = json['name'] as String,
      slug = json['slug'] as String?;

  final String name;
  final String? slug;

  Map<String, dynamic> toPublicJson() => {'name': name, 'slug': slug};
}

class ProgrammeSession {
  const ProgrammeSession({
    required this.start,
    required this.end,
    required this.location,
    this.localStart,
    this.localEnd,
  });

  factory ProgrammeSession.fromJson(Map<String, dynamic> json) {
    final start = json['start'] as String;
    final stop = json['stop'] as String;
    return ProgrammeSession(
      start: _instant(start),
      end: _instant(stop),
      location: json['location'] as String,
      localStart: _wallTime(start),
      localEnd: _wallTime(stop),
    );
  }

  final DateTime start;
  final DateTime end;
  final String location;
  final DateTime? localStart;
  final DateTime? localEnd;

  Map<String, dynamic> toPublicJson() => {
    'start': _withOffset(start, localStart),
    'stop': _withOffset(end, localEnd),
    'location': location,
  };

  static String _withOffset(DateTime instant, DateTime? wallTime) {
    final utc = instant.toUtc();
    if (wallTime == null) return utc.toIso8601String();
    final offset = wallTime.difference(utc).inMinutes;
    final wall = wallTime.toIso8601String().replaceFirst(RegExp(r'Z$'), '');
    final hours = (offset.abs() ~/ 60).toString().padLeft(2, '0');
    final minutes = (offset.abs() % 60).toString().padLeft(2, '0');
    return '$wall${offset < 0 ? '-' : '+'}$hours:$minutes';
  }

  static final _zone = RegExp(r'[Tt ].*?(?:[zZ]|[+-]\d{2}(?::?\d{2})?)$');
  static final _zoneSuffix = RegExp(r'(?:[zZ]|[+-]\d{2}(?::?\d{2})?)$');

  static DateTime _instant(String value) {
    if (_zone.hasMatch(value)) return DateTime.parse(value).toUtc();
    // Legacy timestamps without a timezone are venue clock time, not the
    // timezone of the phone that happened to parse them.
    return kpWallTimeToInstant(_wallTime(value));
  }

  // Keep source wall-clock fields only to support round-tripping cached data.
  // All display paths convert the authoritative instant to the edition zone.
  static DateTime _wallTime(String value) => DateTime.parse(
    '${_zone.hasMatch(value) ? value.replaceFirst(_zoneSuffix, '') : value}Z',
  );
}

class ProgrammeItem {
  ProgrammeItem.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      name = json['name'] as String,
      description = json['description'] as String,
      area = ProgrammeCategory.fromJson(json['area'] as Map<String, dynamic>),
      format = ProgrammeCategory.fromJson(
        json['format'] as Map<String, dynamic>,
      ),
      approved = json['approved'] as bool? ?? true,
      complexity = _programmeRating(json['complexity']),
      interaction = _programmeRating(json['interaction']),
      sessions = _entries(
        json['sessions'] ?? const [],
        ProgrammeSession.fromJson,
      );

  final int id;
  final String name;
  final String description;
  final ProgrammeCategory area;
  final ProgrammeCategory format;
  final bool approved;
  final int? complexity;
  final int? interaction;
  final List<ProgrammeSession> sessions;

  Map<String, dynamic> toPublicJson() => {
    'id': id,
    'name': name,
    'description': description,
    'area': area.toPublicJson(),
    'format': format.toPublicJson(),
    'approved': approved,
    if (complexity != null) 'complexity': complexity,
    if (interaction != null) 'interaction': interaction,
    'sessions': sessions.map((session) => session.toPublicJson()).toList(),
  };
}

int? _programmeRating(Object? value) =>
    value is int && value >= 1 && value <= 5 ? value : null;

class Participant {
  Participant.fromJson(Map<String, dynamic> json)
    : email = json['email'] as String,
      firstName = json['first_name'] as String,
      lastName = json['last_name'] as String,
      nickname = json['nickname'] as String?;

  final String email;
  final String firstName;
  final String lastName;
  final String? nickname;

  String get displayName {
    final name = '$firstName $lastName'.trim();
    return nickname?.trim().isNotEmpty == true ? nickname!.trim() : name;
  }
}

class Purchase {
  Purchase.fromJson(Map<String, dynamic> json)
    : name = json['name'] as String,
      participantName = json['participant_name'] as String?;

  final String name;
  final String? participantName;
}

class MyKp {
  MyKp.fromJson(Map<String, dynamic> json)
    : profile = Participant.fromJson(json['profile'] as Map<String, dynamic>),
      tickets = _entries(json['tickets'], Purchase.fromJson),
      addons = _entries(json['addons'], Purchase.fromJson),
      programmeItems = _entries(
        json['programme_items'],
        ProgrammeItem.fromJson,
      ),
      scheduledActivities = _entries(
        json['scheduled_activities'] ?? const [],
        ProgrammeItem.fromJson,
      );

  final Participant profile;
  final List<Purchase> tickets;
  final List<Purchase> addons;
  final List<ProgrammeItem> programmeItems;
  final List<ProgrammeItem> scheduledActivities;
}

List<ProgrammeItem> parseProgramme(Object? data) =>
    _entries(data, ProgrammeItem.fromJson);

List<T> _entries<T>(Object? data, T Function(Map<String, dynamic>) read) =>
    List.unmodifiable(
      (data as List<dynamic>).map(
        (entry) => read(entry as Map<String, dynamic>),
      ),
    );
