import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/info/information_screen.dart';
import 'package:kp_sk_app/features/notifications/push_notifications.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';
import 'package:kp_sk_app/l10n/conference_localizations.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'does not register or display messages before explicit opt-in',
    () async {
      final source = _FakePushSource()
        ..initial = const PushUpdate(id: 'old', title: 'Earlier update');
      final controller = PushNotificationsController(source);
      addTearDown(source.close);
      addTearDown(controller.dispose);

      await controller.start();
      source.foregroundEvents.add(const PushUpdate(title: 'Not opted in'));
      expect(controller.recent, isEmpty);
      expect(source.permissionRequests, 0);
      expect(source.enables, 0);

      source.allowed = false;
      await controller.setEnabled(true);
      expect(controller.error, PushUpdateError.permissionDenied);
      expect(controller.enabled, isFalse);
      expect(source.enables, 0);

      source.allowed = true;
      await controller.setEnabled(true);
      expect(controller.error, isNull);
      expect(controller.enabled, isTrue);
      expect(source.enables, 1);

      source.foregroundEvents.add(
        const PushUpdate(
          id: 'live',
          title: ' Room change ',
          body: ' Try Room B. ',
        ),
      );
      source.openedEvents.add(
        const PushUpdate(
          id: 'live',
          title: 'Same message tapped from the tray',
        ),
      );
      expect(controller.recent, hasLength(1));
      expect(controller.newest?.title, 'Room change');
      expect(controller.newest?.body, 'Try Room B.');

      await controller.setEnabled(false);
      expect(controller.enabled, isFalse);
      expect(source.disables, 1);
      source.foregroundEvents.add(const PushUpdate(title: 'After opt-out'));
      expect(controller.recent, hasLength(1));
    },
  );

  test(
    'records an opted-in cold start and an opened notification once',
    () async {
      final source = _FakePushSource()
        ..enabled = true
        ..initial = const PushUpdate(id: 'cold', body: 'New room');
      final controller = PushNotificationsController(source);
      addTearDown(source.close);
      addTearDown(controller.dispose);

      await controller.start();
      await controller.start();
      source.openedEvents.add(const PushUpdate(id: 'cold', body: 'Duplicate'));
      source.openedEvents.add(const PushUpdate(id: 'warm', title: 'Now open'));
      expect(source.permissionRequests, 0);
      expect(controller.recent.map((update) => update.id), ['warm', 'cold']);
    },
  );

  test('inbox keeps unread and seen updates across app restarts', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final source = _FakePushSource()..enabled = true;
    addTearDown(source.close);
    final store = _MemoryInbox()
      ..journal['first'] = const PushUpdate(id: 'a', title: 'Room change')
      ..journal['duplicate'] = const PushUpdate(id: 'a', title: 'Room change');
    final original = PushNotificationsController(source, inbox: store);
    await original.start();
    expect(original.unreadCount, 1);
    expect(store.journal, isEmpty);
    original.openInbox();
    await Future<void>.delayed(Duration.zero);
    expect(original.unreadCount, 0);
    original.closeInbox();
    original.dispose();

    store.journal['next'] = const PushUpdate(id: 'b', title: 'Cancellation');
    final restarted = PushNotificationsController(source, inbox: store);
    addTearDown(restarted.dispose);
    await restarted.start();
    expect(restarted.unreadCount, 1);
    expect(restarted.recent.map((update) => update.id), ['b', 'a']);
    source.openedEvents.add(const PushUpdate(id: 'b', title: 'Cancellation'));
    expect(restarted.unreadCount, 1);
  });

  testWidgets(
    'Settings controls opt-in and the More bell opens a read-only inbox',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final source = _FakePushSource();
      final controller = PushNotificationsController(source);
      final prefs = ValueNotifier(const AppPreferences());
      addTearDown(source.close);
      addTearDown(controller.dispose);
      addTearDown(prefs.dispose);
      await controller.start();

      await tester.pumpWidget(
        PushNotificationsScope(
          controller: controller,
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: conferenceLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (_, child) => PushNotificationsViewport(child: child!),
            home: Scaffold(
              body: Builder(
                builder: (context) => InformationScreen(
                  onSettings: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => SettingsScreen(
                        preferences: prefs,
                        onChanged: (_) async => true,
                        showDownloads: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final bell = find.byKey(const Key('more-event-updates'));
      expect(bell.hitTestable(), findsOneWidget);
      expect(find.text('Event updates'), findsNothing);
      final settings = find.byKey(const Key('info-settings'));
      await tester.scrollUntilVisible(settings, 150);
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(source.permissionRequests, 0);
      expect(find.text('Event updates'), findsNothing);
      final toggle = find.byKey(const Key('public-event-notifications'));
      await tester.scrollUntilVisible(toggle, 150);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(source.permissionRequests, 1);
      expect(source.enables, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();

      source.foregroundEvents.add(
        const PushUpdate(
          id: 'event-demo',
          title: 'Room change',
          body: 'Room B',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Room change\nRoom B'), findsOneWidget);
      await tester.dragUntilVisible(
        bell.hitTestable(),
        find.byType(Scrollable).first,
        const Offset(0, 170),
      );
      final badge = find.descendant(of: bell, matching: find.byType(Badge));
      expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
      expect(
        find.descendant(of: badge, matching: find.text('1')),
        findsOneWidget,
      );
      await tester.tap(bell);
      await tester.pumpAndSettle();
      expect(find.text('Room change'), findsOneWidget);
      expect(find.byKey(const Key('public-event-notifications')), findsNothing);
      expect(controller.unreadCount, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);
    },
  );
}

class _MemoryInbox implements PushInboxStore {
  List<PushInboxEntry> entries = [];
  final journal = <String, PushUpdate?>{};

  @override
  Future<List<PushInboxEntry>> load() async => List.of(entries);

  @override
  Future<void> save(List<PushInboxEntry> changed) async {
    entries = List.of(changed);
  }

  @override
  Future<Map<String, PushUpdate?>> pending() async => Map.of(journal);

  @override
  Future<void> acknowledge(Iterable<String> names) async {
    for (final name in names) {
      journal.remove(name);
    }
  }
}

class _FakePushSource implements PushUpdateSource {
  final foregroundEvents = StreamController<PushUpdate>.broadcast(sync: true);
  final openedEvents = StreamController<PushUpdate>.broadcast(sync: true);
  PushUpdate? initial;
  bool allowed = true;
  @override
  bool enabled = false;
  int permissionRequests = 0;
  int enables = 0;
  int disables = 0;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return allowed;
  }

  @override
  Future<void> enable() async {
    enables++;
    enabled = true;
  }

  @override
  Future<void> disable() async {
    disables++;
    enabled = false;
  }

  @override
  Stream<PushUpdate> get foreground => foregroundEvents.stream;

  @override
  Stream<PushUpdate> get opened => openedEvents.stream;

  @override
  Future<PushUpdate?> initialMessage() async => initial;

  Future<void> close() async {
    await foregroundEvents.close();
    await openedEvents.close();
  }
}
