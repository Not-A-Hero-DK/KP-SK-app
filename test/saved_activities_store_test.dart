import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/programme/saved_activities_store_io.dart';

void main() {
  test('persists additions and removals across store instances', () async {
    final directory = await Directory.systemTemp.createTemp('kp-saved-');
    addTearDown(() => directory.delete(recursive: true));
    Future<Directory> storageDirectory() async => directory;

    final store = FileSavedActivitiesStore(directory: storageDirectory);
    expect(await store.read(), isEmpty);
    await store.write({'another-kp-activity', 'kp-activity'});
    expect(await FileSavedActivitiesStore(directory: storageDirectory).read(), {
      'another-kp-activity',
      'kp-activity',
    });

    await store.write({'kp-activity'});
    expect(await FileSavedActivitiesStore(directory: storageDirectory).read(), {
      'kp-activity',
    });
  });
}
