import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import 'saved_activities_store.dart';

export 'saved_activities_store.dart';

enum ConferenceEvent { aWeek, knudepunkt }

enum ProgrammeFormat {
  presentation,
  panel,
  conversation,
  workshop,
  larp,
  roomParty,
  miscellaneous,
}

enum ProgrammeArea {
  recreational,
  operation,
  engineering,
  navigation,
  research,
}

class Activity {
  Activity.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      event = ConferenceEvent.values.byName(json['event'] as String),
      title = json['title'] as String,
      format = ProgrammeFormat.values.byName(json['format'] as String),
      area = ProgrammeArea.values.byName(json['area'] as String),
      start = _parseInstant(json['start'] as String),
      end = _parseInstant(json['end'] as String),
      room = json['room'] as String,
      description = json['description'] as String,
      complexity = json['complexity'] as int,
      interaction = json['interaction'] as int {
    if (id.isEmpty ||
        !end.isAfter(start) ||
        complexity < 1 ||
        complexity > 5 ||
        interaction < 1 ||
        interaction > 5) {
      throw FormatException('Invalid activity: $id');
    }
  }

  final String id;
  final ConferenceEvent event;
  final String title;
  final ProgrammeFormat format;
  final ProgrammeArea area;
  final DateTime start;
  final DateTime end;
  final String room;
  final String description;
  final int complexity;
  final int interaction;

  bool overlaps(Activity other) =>
      id != other.id && start.isBefore(other.end) && other.start.isBefore(end);

  static DateTime _parseInstant(String value) {
    final instant = DateTime.parse(value);
    if (!instant.isUtc) {
      throw const FormatException('Activity time must include a UTC offset');
    }
    return instant;
  }
}

Future<List<Activity>> loadPreviewProgramme() async {
  final source = await rootBundle.loadString('assets/programme_preview.json');
  final entries = jsonDecode(source) as List<dynamic>;
  final activities = entries
      .map((entry) => Activity.fromJson(entry as Map<String, dynamic>))
      .toList();
  if (activities.map((activity) => activity.id).toSet().length !=
      activities.length) {
    throw const FormatException('Duplicate activity IDs in preview');
  }
  activities.sort((first, second) {
    final time = first.start.compareTo(second.start);
    return time == 0 ? first.id.compareTo(second.id) : time;
  });
  return List.unmodifiable(activities);
}

class ProgrammeController extends ChangeNotifier {
  ProgrammeController(this.activities, this._store, Set<String> saved)
    : _saved = Set.of(saved);

  final List<Activity> activities;
  final SavedActivitiesStore _store;
  Set<String> _saved;
  bool _saving = false;
  bool _disposed = false;

  bool get saving => _saving;
  bool isSaved(Activity activity) => _saved.contains(activity.id);

  bool hasConflict(Activity activity) =>
      isSaved(activity) &&
      activities.any((other) => isSaved(other) && activity.overlaps(other));

  Future<void> toggle(Activity activity) async {
    if (_saving) return;
    final next = Set.of(_saved);
    if (!next.remove(activity.id)) next.add(activity.id);
    _saving = true;
    notifyListeners();
    try {
      await _store.write(next);
      _saved = next;
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
