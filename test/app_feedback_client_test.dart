import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kp_sk_app/features/feedback/app_feedback_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final endpoint = Uri.parse('https://feedback.example.test/publish');

  Matcher failsAs(AppFeedbackFailure failure) => throwsA(
    isA<AppFeedbackException>().having((e) => e.failure, 'failure', failure),
  );

  test(
    'only an explicit HTTPS endpoint without URL credentials is enabled',
    () {
      for (final url in [
        '',
        'not an endpoint',
        '//feedback.example.test/publish',
        'http://feedback.example.test/publish',
        'https://owner:secret@feedback.example.test/publish',
        'https://feedback.example.test/publish?token=secret',
        'https://feedback.example.test/publish#fragment',
      ]) {
        expect(parseAppFeedbackEndpoint(url), isNull, reason: url);
      }
      expect(parseAppFeedbackEndpoint(endpoint.toString()), endpoint);
      expect(
        parseAppFeedbackEndpoint(
          endpoint.toString(),
          browserLocation: Uri.parse('https://feedback.example.test/book'),
        ),
        isNull,
      );
      expect(
        parseAppFeedbackEndpoint(
          endpoint.toString(),
          browserLocation: Uri.parse('https://app.example.test/book'),
        ),
        endpoint,
      );
    },
  );

  test(
    'only submit transports a message; diagnostics are omitted by default',
    () async {
      var requests = 0;
      final client = AppFeedbackClient(
        endpoint,
        createClient: () => MockClient((request) async {
          requests++;
          expect(request.method, 'POST');
          expect(request.url, endpoint);
          expect(request.followRedirects, isFalse);
          expect(
            request.headers['content-type'],
            'application/json; charset=utf-8',
          );
          expect(request.headers.keys.map((key) => key.toLowerCase()).toSet(), {
            'content-type',
          });
          expect(jsonDecode(request.body), {
            'schema': 1,
            'message': 'En idé 🧭',
          });
          return http.Response('', 204);
        }),
      );
      expect(requests, 0);
      await expectLater(
        client.submit('   '),
        failsAs(AppFeedbackFailure.invalidMessage),
      );
      await expectLater(
        client.submit('a' * 2001),
        failsAs(AppFeedbackFailure.invalidMessage),
      );
      expect(requests, 0);
      await client.submit('  En idé 🧭  ');
      expect(requests, 1);
    },
  );

  test('only the disclosed opted-in diagnostic fields are included', () async {
    final client = AppFeedbackClient(
      endpoint,
      createClient: () => MockClient((request) async {
        expect(jsonDecode(request.body), {
          'schema': 1,
          'message': 'Text',
          'diagnostics': {
            'platform': 'android',
            'version': '1.0.0',
            'build': '6',
          },
        });
        return http.Response('', 204);
      }),
    );
    await client.submit(
      'Text',
      diagnostics: const AppFeedbackDiagnostics(
        platform: AppFeedbackPlatform.android,
        version: '1.0.0',
        build: '6',
      ),
    );
  });

  test('missing app information can still be submitted', () async {
    final client = AppFeedbackClient(
      endpoint,
      createClient: () => MockClient((request) async {
        expect(jsonDecode(request.body), {
          'schema': 1,
          'message': 'Text',
          'diagnostics': {'platform': 'ios'},
        });
        return http.Response('', 204);
      }),
    );
    await client.submit(
      'Text',
      diagnostics: const AppFeedbackDiagnostics(
        platform: AppFeedbackPlatform.ios,
      ),
    );
  });

  test('no automatic retry, and a user-requested retry can succeed', () async {
    var requests = 0;
    final client = AppFeedbackClient(
      endpoint,
      createClient: () => MockClient((_) async {
        requests++;
        if (requests == 1) throw http.ClientException('Offline');
        return http.Response('', 204);
      }),
    );
    await expectLater(
      client.submit('Text'),
      failsAs(AppFeedbackFailure.notConfirmed),
    );
    expect(requests, 1);
    await client.submit('Text');
    expect(requests, 2);
  });

  test('rotating or generic 2xx responses do not report success', () async {
    for (final (code, failure) in [
      (200, AppFeedbackFailure.notConfirmed),
      (302, AppFeedbackFailure.notConfirmed),
      (429, AppFeedbackFailure.rateLimited),
      (503, AppFeedbackFailure.notConfirmed),
    ]) {
      final client = AppFeedbackClient(
        endpoint,
        createClient: () => MockClient((_) async => http.Response('', code)),
      );
      await expectLater(client.submit('Text'), failsAs(failure));
    }
  });

  test('a stalled request times out without an automatic retry', () async {
    var requests = 0;
    final client = AppFeedbackClient(
      endpoint,
      timeout: const Duration(milliseconds: 5),
      createClient: () => MockClient((_) async {
        requests++;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return http.Response('', 204);
      }),
    );
    await expectLater(
      client.submit('Text'),
      failsAs(AppFeedbackFailure.notConfirmed),
    );
    expect(requests, 1);
  });
}
