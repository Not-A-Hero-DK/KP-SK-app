import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';
import 'package:kp_sk_app/features/today/today_announcements.dart';
import 'package:material_ui/material_ui.dart';

const _wifiDismissId = 'venue-wifi:kp-2027:v1';
const _wifiCardKey = ValueKey(_wifiDismissId);
const _wifiDismissKey = Key('today-dismiss-wifi');
const _wifiQuestion = 'How do I connect to Wi-Fi?';

void main() {
  testWidgets(
    'bundled Wi-Fi appears with welcome or news; dismissal persists, not in FAQ',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(380, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final preferences = _Preferences();
      final announcements = ValueNotifier<List<TodayAnnouncement>>([]);
      addTearDown(announcements.dispose);
      Future<void> start() async {
        await tester.pumpWidget(
          ConferenceApp(
            store: _Favourites(),
            preferencesStore: preferences,
            todayAnnouncements: announcements,
          ),
        );
        await tester.pumpAndSettle();
      }

      // No configured HTTP feeds or sign-in. The initial data is bundled.
      await start();
      final wifiCard = find.byKey(_wifiCardKey);
      final wifiBody = find.textContaining('VIC-GUEST');
      expect(find.text('Thanks for using the app!'), findsOneWidget);
      expect(wifiCard, findsOneWidget);
      expect(find.descendant(of: wifiCard, matching: wifiBody), findsOneWidget);
      _expectWifiDetails(tester, wifiBody);

      const notice = TodayAnnouncement(
        id: 'friday-update',
        title: 'The workshop moved',
        body: 'It is now in the Games Lab.',
      );
      announcements.value = [notice];
      await tester.pumpAndSettle();
      expect(find.text(notice.title), findsOneWidget);
      expect(wifiCard, findsOneWidget);
      final dismiss = find.byKey(_wifiDismissKey);
      await tester.ensureVisible(dismiss);
      await tester.tap(dismiss);
      await tester.pumpAndSettle();
      expect(wifiCard, findsNothing);
      expect(find.text(notice.title), findsOneWidget);
      expect(preferences.data['dismissedTodayNewsIds'], [_wifiDismissId]);

      await tester.pumpWidget(const SizedBox.shrink());
      await start();
      expect(wifiCard, findsNothing);
      expect(find.text(notice.title), findsOneWidget);
      announcements.value = [];
      await tester.pumpAndSettle();
      expect(find.text('Thanks for using the app!'), findsOneWidget);

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      final desk = find.text('Information desk & FAQ');
      await tester.ensureVisible(desk);
      await tester.tap(desk);
      await tester.pumpAndSettle();
      final question = find.text(_wifiQuestion);
      await tester.ensureVisible(question);
      await tester.tap(question);
      await tester.pumpAndSettle();
      _expectWifiDetails(tester, wifiBody);
      expect(tester.takeException(), isNull);
    },
  );
}

void _expectWifiDetails(WidgetTester tester, Finder finder) {
  expect(finder, findsOneWidget);
  expect(
    tester.widget<Text>(finder).data,
    'Both networks are open. No password is needed.\n'
    'Sportshotel Vejen — Sportshotel Vejen only.\n'
    'VIC-GUEST — Danhostel Vejen and Vejen Idrætscenter.',
  );
}

class _Preferences implements AppPreferencesStore {
  Map<String, dynamic> data = {'languageCode': 'en'};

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
