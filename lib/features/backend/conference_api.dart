import 'api_models.dart';

abstract interface class ConferenceApi {
  String get programmeSource;
  Future<List<ProgrammeItem>> loadProgramme();
  Future<MyKp?> loadAccount();
  Future<MyKp> signIn(String email, String password);
  Future<void> signOut();
  void close();
}

class PublicProgrammeSnapshot {
  const PublicProgrammeSnapshot(
    this.items,
    this.fetchedAt, {
    this.schedulePublished,
  });

  final List<ProgrammeItem> items;
  final DateTime fetchedAt;
  final bool? schedulePublished;
}

abstract interface class ProgrammePublicationApi implements ConferenceApi {
  /// Null means the backend has not reported its publication setting.
  bool? get schedulePublished;
}

abstract interface class CachedProgrammeApi implements ConferenceApi {
  Future<PublicProgrammeSnapshot?> loadCachedProgramme();
  DateTime? get lastProgrammeSavedAt;
}

class AccountApiUnavailable implements Exception {
  const AccountApiUnavailable();
}

class InvalidCredentials implements Exception {
  const InvalidCredentials();
}
