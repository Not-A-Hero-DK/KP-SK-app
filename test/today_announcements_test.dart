import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kp_sk_app/features/today/today_announcements.dart';

const feed =
    '{"version":1,"announcements":['
    '{"id":"arrival","title":"Arrival","body":"Doors open at 15:00.",'
    '"expiresAt":"2027-03-04T17:00:00Z"}]}';

class MemoryCache implements TodayAnnouncementCache {
  MemoryCache([this.content]);
  String? content;

  @override
  Future<String?> read() async => content;

  @override
  Future<void> write(String value) async => content = value;
}

void main() {
  test('Remote Config takes priority and supports localized records offline', () async {
    final cache = MemoryCache();
    var online = true;
    final controller = TodayAnnouncementsController(
      cache: cache,
      clock: () => DateTime.utc(2027, 3, 4, 14),
      loadRemoteConfig: () async {
        if (!online) throw StateError('offline');
        return '{"version":1,"announcements":[{"id":"kp27-app-note-v1","title":"A note","body":"Welcome",'
            '"translations":{"da":{"title":"En besked","body":"Velkommen"}}}]}';
      },
      client: MockClient(
        (_) async => throw StateError('Unexpected HTTP request'),
      ),
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(controller.value.single.titleFor('da'), 'En besked');
    expect(controller.value.single.bodyFor('sv'), 'Welcome');
    online = false;
    await controller.refresh();
    expect(controller.value.single.title, 'A note');
    expect(cache.content, contains('kp27-app-note-v1'));
  });
  test('only HTTPS endpoints and debug loopback are accepted', () {
    expect(
      todayAnnouncementsEndpoint('https://example.com/kp/news.json'),
      isNotNull,
    );
    expect(
      todayAnnouncementsEndpoint('http://127.0.0.1:8000/news.json'),
      isNotNull,
    );
    expect(todayAnnouncementsEndpoint('http://example.com/news.json'), isNull);
    expect(
      todayAnnouncementsEndpoint('https://user:secret@example.com'),
      isNull,
    );
    expect(todayAnnouncementsEndpoint(''), isNull);
  });

  test('published news loads, remains readable offline and expires', () async {
    final cache = MemoryCache();
    var now = DateTime.utc(2027, 3, 4, 15);
    var online = true;
    final client = MockClient(
      (request) async =>
          online ? http.Response(feed, 200) : http.Response('', 503),
    );
    final controller = TodayAnnouncementsController(
      endpoint: Uri.https('example.com', '/news.json'),
      client: client,
      cache: cache,
      clock: () => now,
    );
    await controller.refresh();
    expect(controller.value.single.id, 'arrival');
    expect(cache.content, feed);
    controller.dispose();

    online = false;
    final offline = TodayAnnouncementsController(
      endpoint: Uri.https('example.com', '/news.json'),
      client: MockClient((request) async => http.Response('', 503)),
      cache: cache,
      clock: () => now,
    );
    addTearDown(offline.dispose);
    await offline.refresh();
    expect(offline.value.single.title, 'Arrival');
    now = DateTime.utc(2027, 3, 4, 17);
    await offline.refresh();
    expect(offline.value, isEmpty);
  });

  test(
    'malformed items preserve the last good feed; an empty feed clears it',
    () async {
      var payload = '{"version":1,"announcements":[{"id":"bad"}]}';
      final cache = MemoryCache(feed);
      final controller = TodayAnnouncementsController(
        endpoint: Uri.https('example.com', '/news.json'),
        client: MockClient((request) async => http.Response(payload, 200)),
        cache: cache,
        clock: () => DateTime.utc(2027, 3, 4, 14),
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(controller.value.single.id, 'arrival');
      expect(cache.content, feed);
      payload = '{"version":1,"announcements":[]}';
      await controller.refresh();
      expect(controller.value, isEmpty);
      expect(cache.content, payload);
    },
  );
}
