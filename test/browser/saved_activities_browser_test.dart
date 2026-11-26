@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/programme/saved_activities_store_web.dart';

void main() {
  test('browser favourites survive a new store and can be removed', () async {
    final store = BrowserSavedActivitiesStore();
    await store.write({});
    addTearDown(() => store.write({}));

    await store.write({'session-1', 'session-2'});
    expect(await BrowserSavedActivitiesStore().read(), {
      'session-1',
      'session-2',
    });

    await store.write({'session-2'});
    expect(await BrowserSavedActivitiesStore().read(), {'session-2'});
  });
}
