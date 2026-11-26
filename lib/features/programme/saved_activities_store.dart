abstract interface class SavedActivitiesStore {
  Future<Set<String>> read();
  Future<void> write(Set<String> ids);
}
