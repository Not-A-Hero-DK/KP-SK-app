import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kp_sk_app/features/feedback/app_feedback_client.dart';
import 'package:kp_sk_app/features/feedback/app_feedback_form.dart';
import 'package:kp_sk_app/l10n/conference_localizations.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the feedback entry is absent when no endpoint is configured', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const Scaffold(body: AppFeedbackEntry())));
    expect(find.text('Write feedback in the app'), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets(
    'explicit send, default privacy, failed send and deliberate retry',
    (tester) async {
      final payloads = <Map<String, dynamic>>[];
      final client = _client((request) async {
        payloads.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('', payloads.length == 1 ? 503 : 204);
      });
      await tester.pumpWidget(
        _app(
          AppFeedbackPage(
            client: client,
            loadDiagnostics: () async => const AppFeedbackDiagnostics(
              platform: AppFeedbackPlatform.android,
              version: '1.0.0',
              build: '6',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final message = find.byKey(const Key('app-feedback-message'));
      final details = find.byKey(const Key('app-feedback-diagnostics'));
      final submit = find.byKey(const Key('app-feedback-submit'));
      expect(find.text('Android · 1.0.0 · #6'), findsOneWidget);
      expect(tester.widget<CheckboxListTile>(details).value, isFalse);
      expect(payloads, isEmpty);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.text('Write between 1 and 2,000 characters.'),
        findsOneWidget,
      );
      expect(payloads, isEmpty);

      await tester.ensureVisible(message);
      await tester.enterText(message, 'Keep this on failure');
      expect(payloads, isEmpty);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(payloads.single, {'schema': 1, 'message': 'Keep this on failure'});
      expect(find.text('Keep this on failure'), findsOneWidget);
      expect(find.textContaining("couldn't confirm delivery"), findsOneWidget);

      await tester.ensureVisible(details);
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(payloads.length, 1, reason: 'opting in does not send anything');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(payloads.last, {
        'schema': 1,
        'message': 'Keep this on failure',
        'diagnostics': {
          'platform': 'android',
          'version': '1.0.0',
          'build': '6',
        },
      });
      expect(payloads.length, 2);
      expect(
        find.text('Thanks for your feedback. It was received.'),
        findsOneWidget,
      );
      expect(find.text('Keep this on failure'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('missing diagnostics leave the form usable at large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final client = _client((request) async {
      expect(jsonDecode(request.body), {'schema': 1, 'message': 'Message'});
      return http.Response('', 204);
    });
    await tester.pumpWidget(
      _app(
        AppFeedbackPage(
          client: client,
          loadDiagnostics: () async => throw StateError('Not available'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app-feedback-diagnostics')), findsNothing);
    final message = find.byKey(const Key('app-feedback-message'));
    final submit = find.byKey(const Key('app-feedback-submit'));
    await tester.enterText(message, 'Message');
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      submit.hitTestable(),
      find.byType(ListView),
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(submit.hitTestable(), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(
      find.text('Thanks for your feedback. It was received.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

AppFeedbackClient _client(Future<http.Response> Function(http.Request) send) =>
    AppFeedbackClient(
      Uri.parse('https://feedback.example.test/report'),
      createClient: () => MockClient(send),
    );

Widget _app(Widget home) => MaterialApp(
  localizationsDelegates: conferenceLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);
