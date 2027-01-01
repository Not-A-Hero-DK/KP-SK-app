import 'dart:async';

import 'package:flutter/foundation.dart';

import '../backend/api_models.dart';
import '../backend/programme_load_failure.dart';
import 'saved_activities_store.dart';

export 'saved_activities_store.dart';

class Activity {
  Activity.fromProgrammeItem(ProgrammeItem item, String source)
    : id = '$source#${item.id}',
      title = item.name,
      description = item.description,
      programmeItem = item,
      sessions = List.unmodifiable(
        [...item.sessions]..sort((a, b) => a.start.compareTo(b.start)),
      );

  final String id;
  final String title;
  final ProgrammeItem programmeItem;
  final List<ProgrammeSession> sessions;
  final String description;

  bool overlaps(Activity other) =>
      id != other.id &&
      sessions.any(
        (session) => other.sessions.any(
          (otherSession) =>
              session.start.isBefore(otherSession.end) &&
              otherSession.start.isBefore(session.end),
        ),
      );
}

class ProgrammeController extends ChangeNotifier {
  ProgrammeController(
    List<Activity> activities,
    this._store,
    Set<String> saved, {
    this._refreshProgramme,
    this.cacheTimestamp,
    this.publicationStatus,
  }) : _activities = activities,
       _saved = Set.of(saved);

  List<Activity> _activities;
  final Future<List<Activity>> Function()? _refreshProgramme;
  final SavedActivitiesStore _store;
  Set<String> _saved;
  bool _saving = false;
  bool _disposed = false;
  bool _loading = false;
  ProgrammeLoadFailure? _loadFailure;
  DateTime? _lastOnlineRefreshAt;
  DateTime? _lastRefreshAttemptAt;
  final DateTime? Function()? cacheTimestamp;
  final bool? Function()? publicationStatus;

  bool? get schedulePublished => publicationStatus?.call();

  DateTime? get cachedAt => cacheTimestamp?.call();

  /// The last successful fetch, independent of whether storage accepted it.
  /// After restart, a saved snapshot proves when its online fetch succeeded.
  DateTime? get lastOnlineRefreshAt => _lastOnlineRefreshAt ?? cachedAt;
  DateTime? get lastRefreshAttemptAt => _lastRefreshAttemptAt;

  List<Activity> get activities => _activities;
  bool get isLive => _refreshProgramme != null;
  bool get loading => _loading;
  bool get loadFailed => _loadFailure != null;
  ProgrammeLoadFailure? get loadFailure => _loadFailure;
  bool get saving => _saving;
  bool isSaved(Activity activity) => _saved.contains(activity.id);

  Future<void> refresh() async {
    final load = _refreshProgramme;
    if (load == null || _loading || _disposed) return;
    _lastRefreshAttemptAt = DateTime.now().toUtc();
    _loading = true;
    _loadFailure = null;
    notifyListeners();
    try {
      _activities = await load();
      _lastOnlineRefreshAt = DateTime.now().toUtc();
    } on ProgrammeLoadFailure catch (failure) {
      _loadFailure = failure;
    } on TimeoutException {
      _loadFailure = ProgrammeLoadFailure.timeout;
    } catch (_) {
      _loadFailure = ProgrammeLoadFailure.unknown;
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  bool hasConflict(Activity activity, {ProgrammeSession? session}) =>
      isSaved(activity) &&
      activities.any(
        (other) =>
            isSaved(other) &&
            other.id != activity.id &&
            (session == null
                ? activity.overlaps(other)
                : other.sessions.any(
                    (otherSession) =>
                        session.start.isBefore(otherSession.end) &&
                        otherSession.start.isBefore(session.end),
                  )),
      );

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
