import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';
import 'package:kp_sk_app/features/today/today_announcements.dart';
import 'package:material_ui/material_ui.dart';

final _welcome = find.text('Thanks for using the app!');
final _close = find.byTooltip('Dismiss news');

void main() {
  testWidgets(
    'welcome links to real feedback, then dismissal survives restart',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(380, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final prefs = _Preferences();
      Future<void> start() async {
        await tester.pumpWidget(
          ConferenceApp(store: _Favourites(), preferencesStore: prefs),
        );
        await tester.pumpAndSettle();
      }

      await start();
      expect(_welcome, findsOneWidget);
      expect(find.text('Browse program'), findsNothing);
      expect(
        find.text('Star activities to build your personal schedule offline.'),
        findsNothing,
      );
      expect(find.text('Going on now'), findsOneWidget);
      await tester.tap(find.byKey(const Key('today-news-about')));
      await tester.pumpAndSettle();
      expect(find.text('Knudepunkt App'), findsOneWidget);
      expect(find.text('Send feedback by email'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(_close);
      await tester.pumpAndSettle();
      expect(_welcome, findsNothing);
      expect(find.text('Going on now'), findsOneWidget);
      expect(find.text('Coming up'), findsOneWidget);
      expect(prefs.data['dismissedTodayNewsIds'], ['welcome:kp-2027:v1']);
      expect(prefs.data['themeMode'], 'dark');
      await tester.pumpWidget(const SizedBox.shrink());
      await start();
      expect(_welcome, findsNothing);
      expect(_close, findsNothing);
      expect(find.text('Going on now'), findsOneWidget);
    },
  );

  testWidgets(
    'new public news appears signed out and dismissed IDs stay hidden',
    (tester) async {
      final prefs = _Preferences();
      final items = ValueNotifier<List<TodayAnnouncement>>([]);
      addTearDown(items.dispose);
      await tester.pumpWidget(
        ConferenceApp(
          store: _Favourites(),
          preferencesStore: prefs,
          todayAnnouncements: items,
        ),
      );
      await tester.pumpAndSettle();
      expect(_welcome, findsOneWidget);

      const change = TodayAnnouncement(
        id: 'friday-room-change',
        title: 'The workshop moved',
        body: 'It is now in the Games Lab.',
      );
      items.value = [change];
      await tester.pumpAndSettle();
      expect(find.text(change.title), findsOneWidget);
      expect(_welcome, findsNothing);
      expect(find.byKey(const Key('today-news-about')), findsNothing);
      await tester.tap(_close);
      await tester.pumpAndSettle();
      expect(_welcome, findsOneWidget);
      expect(prefs.data['dismissedTodayNewsIds'], ['feed:friday-room-change']);

      const fresh = TodayAnnouncement(
        id: 'friday-bus-update',
        title: 'The bus is running late',
        body: 'Please wait inside the foyer.',
      );
      items.value = [change, fresh];
      await tester.pumpAndSettle();
      expect(find.text(change.title), findsNothing);
      expect(find.text(fresh.title), findsOneWidget);
      expect(_welcome, findsNothing);
    },
  );
}

class _Preferences implements AppPreferencesStore {
  Map<String, dynamic> data = {'themeMode': 'dark'};

  @override
  Future<AppPreferences> read() async => AppPreferences.fromJson(data);
  @override
  Future<void> write(AppPreferences preferences) async {
    data = preferences.toJson();
  }
}

class _Favourites implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => {};
  @override
  Future<void> write(Set<String> ids) async {}
}
