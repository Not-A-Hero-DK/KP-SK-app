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
  testWidgets('reduced motion switches cards without an animation', (
    tester,
  ) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await tester.binding.setSurfaceSize(const Size(380, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ConferenceApp(store: _Favourites(), preferencesStore: _Preferences()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('today-news-next')));
    await tester.pump();
    expect(find.byKey(_wifiCardKey), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome:kp-2027:v1')), findsNothing);
  });

  testWidgets('a horizontal swipe moves both cards while the finger is down', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(380, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ConferenceApp(store: _Favourites(), preferencesStore: _Preferences()),
    );
    await tester.pumpAndSettle();
    final welcome = find.byKey(const ValueKey('welcome:kp-2027:v1'));
    final wifi = find.byKey(_wifiCardKey);
    final start = tester.getTopLeft(welcome);
    final size = tester.getSize(welcome);
    final viewport = find.byKey(const Key('today-news-viewport'));
    double height() => tester.getSize(viewport).height;
    void expectInterpolatedHeight(Finder from, Finder to, double restingX) {
      final progress =
          (tester.getTopLeft(from).dx - restingX).abs() / size.width;
      final fromHeight = tester.getSize(from).height;
      final toHeight = tester.getSize(to).height;
      expect(fromHeight, isNot(toHeight));
      expect(progress, allOf(greaterThan(0), lessThan(1)));
      expect(
        height(),
        closeTo(fromHeight + (toHeight - fromHeight) * progress, .01),
      );
    }

    final gesture = await tester.startGesture(tester.getCenter(welcome));
    await gesture.moveBy(const Offset(-24, 0));
    await gesture.moveBy(const Offset(-105, 0));
    await tester.pump();
    expect(tester.getTopLeft(welcome).dx, lessThan(start.dx - 90));
    expect(tester.getTopLeft(wifi).dx, greaterThan(start.dx));
    expect(tester.getTopLeft(wifi).dx, lessThan(start.dx + size.width));
    expect(tester.getTopLeft(welcome).dy, start.dy);
    expect(tester.getTopLeft(wifi).dy, start.dy);
    expect(tester.getSize(welcome), size);
    expectInterpolatedHeight(welcome, wifi, start.dx);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(welcome, findsNothing);
    expect(tester.getTopLeft(wifi), start);
    expect(height(), tester.getSize(wifi).height);

    final reverse = await tester.startGesture(tester.getCenter(wifi));
    await reverse.moveBy(const Offset(24, 0));
    await reverse.moveBy(const Offset(105, 0));
    await tester.pump();
    expect(tester.getTopLeft(wifi).dx, greaterThan(start.dx + 90));
    expect(tester.getTopLeft(welcome).dx, lessThan(start.dx));
    expectInterpolatedHeight(wifi, welcome, start.dx);
    await reverse.up();
    await tester.pumpAndSettle();
    expect(wifi, findsNothing);
    expect(tester.getTopLeft(welcome), start);
    expect(height(), size.height);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Today shows one news card; Wi-Fi dismissal persists independently of the FAQ',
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
      expect(wifiCard, findsNothing);
      expect(find.byKey(const ValueKey('today-news-dot-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('today-news-dot-1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('today-news-next')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final enteringRight = tester.getTopLeft(wifiCard).dx;
      await tester.pumpAndSettle();
      expect(enteringRight, greaterThan(tester.getTopLeft(wifiCard).dx));
      expect(find.text('Thanks for using the app!'), findsNothing);
      expect(find.descendant(of: wifiCard, matching: wifiBody), findsOneWidget);
      _expectWifiDetails(tester, wifiBody);
      await tester.tap(find.byKey(const Key('today-news-previous')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final welcome = find.byKey(const ValueKey('welcome:kp-2027:v1'));
      final enteringLeft = tester.getTopLeft(welcome).dx;
      await tester.pumpAndSettle();
      expect(enteringLeft, lessThan(tester.getTopLeft(welcome).dx));

      const notice = TodayAnnouncement(
        id: 'friday-update',
        title: 'The workshop moved',
        body: 'It is now in the Games Lab.',
      );
      announcements.value = [notice];
      await tester.pumpAndSettle();
      expect(find.text('Thanks for using the app!'), findsOneWidget);
      await tester.tap(find.byKey(const Key('today-news-next')));
      await tester.pumpAndSettle();
      expect(wifiCard, findsOneWidget);
      expect(find.byKey(const ValueKey('today-news-dot-2')), findsOneWidget);
      final dismiss = find.byKey(_wifiDismissKey);
      await tester.ensureVisible(dismiss);
      await tester.tap(dismiss);
      await tester.pumpAndSettle();
      expect(wifiCard, findsNothing);
      expect(find.byKey(const ValueKey('today-news-dot-2')), findsNothing);
      expect(find.text('Thanks for using the app!'), findsOneWidget);
      expect(preferences.data['dismissedTodayNewsIds'], [_wifiDismissId]);
      const revisedWifi = TodayAnnouncement(
        id: 'kp27-venue-wifi-v1',
        title: 'Updated venue Wi-Fi',
        body: 'Same card, updated wording.',
      );
      announcements.value = [notice, revisedWifi];
      await tester.pumpAndSettle();
      expect(find.text(revisedWifi.title), findsNothing);
      expect(find.byKey(const ValueKey('today-news-dot-2')), findsNothing);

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
