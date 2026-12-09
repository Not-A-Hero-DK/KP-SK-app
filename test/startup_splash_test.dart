import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/app/startup_splash.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/conference_api.dart';
import 'package:kp_sk_app/features/programme/programme.dart';

void main() {
  testWidgets('fast startup skips the splash entirely', (tester) async {
    await tester.pumpWidget(ConferenceApp(store: _Store()));
    expect(find.byType(StartupSplash), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Thanks for using the app!'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(StartupSplash), findsNothing);
  });

  testWidgets(
    'slow startup shows splash after 300 ms, then opens immediately',
    (tester) async {
      final backend = Completer<ConferenceApi?>();
      await tester.pumpWidget(
        ConferenceApp(store: _Store(), backendLoader: () => backend.future),
      );
      await tester.pump(const Duration(milliseconds: 299));
      expect(find.byType(StartupSplash), findsNothing);

      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(StartupSplash), findsOneWidget);
      expect(find.byKey(const ValueKey('startup-space-logo')), findsOneWidget);

      backend.complete(null);
      await tester.pump();
      await tester.pump();
      expect(find.byType(StartupSplash), findsNothing);
      expect(find.text('Thanks for using the app!'), findsOneWidget);
    },
  );

  testWidgets('the splash never waits for the live programme request', (
    tester,
  ) async {
    final backend = _PendingProgramme();
    await tester.pumpWidget(ConferenceApp(store: _Store(), backend: backend));
    await tester.pump(const Duration(milliseconds: 350));
    expect(backend.requested, isTrue);
    expect(backend.result.isCompleted, isFalse);
    expect(find.byType(StartupSplash), findsNothing);
    expect(find.text('Thanks for using the app!'), findsOneWidget);
    backend.result.complete([]);
    await tester.pumpAndSettle();
  });

  testWidgets('a failed local startup shows retry rather than getting stuck', (
    tester,
  ) async {
    final pending = Completer<Set<String>>();
    final store = _Store(firstRead: pending);
    await tester.pumpWidget(ConferenceApp(store: store));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(StartupSplash), findsOneWidget);
    pending.completeError(StateError('fixture storage error'));
    await tester.pumpAndSettle();
    expect(find.byType(StartupSplash), findsNothing);
    final retry = Completer<Set<String>>();
    store.firstRead = retry;
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.text('Try again'), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(StartupSplash), findsOneWidget);
    retry.complete(<String>{});
    await tester.pumpAndSettle();
    expect(find.text('Thanks for using the app!'), findsOneWidget);
  });
}

class _Store implements SavedActivitiesStore {
  _Store({this.firstRead});

  Completer<Set<String>>? firstRead;

  @override
  Future<Set<String>> read() async {
    final pending = firstRead;
    firstRead = null;
    return pending == null ? <String>{} : pending.future;
  }

  @override
  Future<void> write(Set<String> ids) async {}
}

class _PendingProgramme implements ConferenceApi {
  bool requested = false;
  final result = Completer<List<ProgrammeItem>>();

  @override
  String get programmeSource => 'https://example.test';
  @override
  Future<List<ProgrammeItem>> loadProgramme() {
    requested = true;
    return result.future;
  }

  @override
  Future<MyKp?> loadAccount() async => null;
  @override
  Future<MyKp> signIn(String email, String password) =>
      throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  void close() {}
}
