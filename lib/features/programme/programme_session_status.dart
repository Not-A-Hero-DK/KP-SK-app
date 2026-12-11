import '../backend/api_models.dart';

enum ProgrammeSessionStatus { unknown, upcoming, inProgress, ended }

ProgrammeSessionStatus programmeSessionStatus(
  ProgrammeSession session,
  DateTime now,
) {
  // The backend can encode an unspecified end with the start instant. It
  // must not be interpreted as a zero-length, already completed session.
  if (!session.end.isAfter(session.start)) {
    return ProgrammeSessionStatus.unknown;
  }
  if (now.isBefore(session.start)) return ProgrammeSessionStatus.upcoming;
  return now.isBefore(session.end)
      ? ProgrammeSessionStatus.inProgress
      : ProgrammeSessionStatus.ended;
}

ProgrammeSessionStatus programmeActivityStatus(
  Iterable<ProgrammeSession> sessions,
  DateTime now,
) {
  var hasSessions = false;
  var hasUnknown = false;
  var hasUpcoming = false;
  for (final session in sessions) {
    hasSessions = true;
    switch (programmeSessionStatus(session, now)) {
      case ProgrammeSessionStatus.inProgress:
        return ProgrammeSessionStatus.inProgress;
      case ProgrammeSessionStatus.unknown:
        hasUnknown = true;
      case ProgrammeSessionStatus.upcoming:
        hasUpcoming = true;
      case ProgrammeSessionStatus.ended:
        break;
    }
  }
  if (!hasSessions || hasUnknown) return ProgrammeSessionStatus.unknown;
  return hasUpcoming
      ? ProgrammeSessionStatus.upcoming
      : ProgrammeSessionStatus.ended;
}

/// Next actual instant at which a known session can change state.
DateTime? nextProgrammeStatusBoundary(
  Iterable<ProgrammeSession> sessions,
  DateTime now,
) {
  DateTime? next;
  for (final session in sessions) {
    final candidate = switch (programmeSessionStatus(session, now)) {
      ProgrammeSessionStatus.upcoming => session.start,
      ProgrammeSessionStatus.inProgress => session.end,
      _ => null,
    };
    if (candidate != null && (next == null || candidate.isBefore(next))) {
      next = candidate;
    }
  }
  return next;
}
