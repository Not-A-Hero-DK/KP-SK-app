import 'book_reading_store_contract.dart';

BookReadingStore createBookReadingStore() => const _NoReadingStore();

class _NoReadingStore implements BookReadingStore {
  const _NoReadingStore();

  @override
  Future<Map<String, Object?>?> read() async => null;

  @override
  Future<void> write(Map<String, Object?> state) async {}
}
