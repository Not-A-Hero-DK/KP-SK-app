import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/conference_api.dart';
import 'package:kp_sk_app/features/backend/public_programme_file_cache.dart';

void main() {
  test(
    'public cache restores programme and event-local times for its origin',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'kp_public_cache_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final cache = PublicProgrammeFileCache(directory: () async => directory);
      final firstSaved = DateTime.utc(2027, 3, 5, 6);
      final latestSaved = firstSaved.add(const Duration(hours: 1));
      final item = ProgrammeItem.fromJson({
        'id': 42,
        'name': 'Published activity',
        'description': 'Public description',
        'area': {'name': 'Programme', 'slug': 'programme'},
        'format': {'name': 'Workshop', 'slug': 'workshop'},
        'sessions': [
          {
            'start': '2027-03-28T15:00:00+02:00',
            'stop': '2027-03-28T16:30:00+02:00',
            'location': 'Room A',
          },
        ],
      });
      const origin = 'https://programme.example.test';
      expect(await cache.read(origin), isNull);
      await cache.write(origin, PublicProgrammeSnapshot([], firstSaved));
      await cache.write(origin, PublicProgrammeSnapshot([item], latestSaved));
      expect(await cache.read('https://other.example.test'), isNull);
      final snapshot = (await cache.read(origin))!;
      expect(snapshot.fetchedAt, latestSaved);
      expect(snapshot.items.single.name, item.name);
      final session = snapshot.items.single.sessions.single;
      expect(session.start.toUtc(), DateTime.utc(2027, 3, 28, 13));
      expect(session.localStart, DateTime.utc(2027, 3, 28, 15));
      expect(session.localEnd, DateTime.utc(2027, 3, 28, 16, 30));
    },
  );
}
