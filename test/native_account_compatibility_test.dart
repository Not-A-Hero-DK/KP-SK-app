import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/backend/conference_api.dart';
import 'package:kp_sk_app/features/backend/native_conference_api.dart';
import 'package:kp_sk_app/features/backend/programme_load_failure.dart';

void main() {
  test('public programme distinguishes 503, permission denial and unpublished success', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final statuses = [
      HttpStatus.serviceUnavailable,
      HttpStatus.forbidden,
      HttpStatus.ok,
    ];
    final paths = <String>[];
    server.listen((request) async {
      paths.add(request.uri.path);
      expect(request.method, 'GET');
      expect(request.cookies, isEmpty);
      request.response.statusCode = statuses.removeAt(0);
      request.response.headers.set('x-kp-schedule-published', 'false');
      request.response.write('[]');
      await request.response.close();
    });
    final api = NativeConferenceApi(
      Uri.parse('http://127.0.0.1:${server.port}'),
      _MemorySession(),
    );
    addTearDown(api.close);
    await expectLater(
      api.loadProgramme(),
      throwsA(ProgrammeLoadFailure.service),
    );
    await expectLater(api.loadProgramme(), throwsA(isA<HttpException>()));
    expect(api.schedulePublished, isNull);
    expect(await api.loadProgramme(), isEmpty);
    expect(api.schedulePublished, isFalse);
    expect(paths, List.filled(3, '/api/v1/programme/'));
  });

  test('a server without the app API never receives a password', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final requests = <String>[];
    server.listen((request) async {
      requests.add('${request.method} ${request.uri.path}');
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    });
    final store = _MemorySession();
    final api = NativeConferenceApi(
      Uri.parse('http://127.0.0.1:${server.port}'),
      store,
    );
    addTearDown(api.close);

    expect(await api.loadAccount(), isNull);
    await expectLater(
      api.signIn('fixture@example.test', 'fixture-password'),
      throwsA(isA<AccountApiUnavailable>()),
    );
    expect(requests, ['GET /api/v1/me/', 'GET /api/v1/me/']);
    expect(store.cookie, isNull);
  });

  test(
    'the website login works if only the mobile login route is missing',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final posts = <String>[];
      server.listen((request) async {
        final response = request.response;
        final path = request.uri.path;
        if (request.method == 'POST') {
          posts.add(path);
          await request.drain<void>();
        }
        switch ((request.method, path)) {
          case ('GET', '/api/v1/me/'):
            if (request.cookies.any((cookie) => cookie.name == 'sessionid')) {
              response.headers.contentType = ContentType.json;
              response.write(
                jsonEncode({
                  'profile': {
                    'email': 'fixture@example.test',
                    'first_name': 'Fixture',
                    'last_name': 'Tester',
                  },
                  'tickets': <Object>[],
                  'addons': <Object>[],
                  'programme_items': <Object>[],
                }),
              );
            } else {
              response.statusCode = HttpStatus.forbidden;
            }
          case ('GET', '/accounts/login/'):
            response.cookies.add(Cookie('csrftoken', 'fixture-csrf'));
          case ('POST', '/accounts/mobile-login/'):
            response.statusCode = HttpStatus.notFound;
          case ('POST', '/accounts/login/'):
            response.statusCode = HttpStatus.found;
            response.headers.set('location', '/api/v1/me/');
            response.cookies.add(
              Cookie('sessionid', 'fixture-session')..maxAge = 600,
            );
          default:
            response.statusCode = HttpStatus.notFound;
        }
        await response.close();
      });
      final store = _MemorySession();
      final api = NativeConferenceApi(
        Uri.parse('http://127.0.0.1:${server.port}'),
        store,
      );
      addTearDown(api.close);
      await api.signIn('fixture@example.test', 'fixture-password');
      expect(posts, ['/accounts/mobile-login/', '/accounts/login/']);
      expect(store.cookie, contains('sessionid=fixture-session'));
    },
  );
}

class _MemorySession implements SessionStore {
  String? cookie;

  @override
  Future<String?> read() async => cookie;

  @override
  Future<void> write(String? value) async => cookie = value;
}
