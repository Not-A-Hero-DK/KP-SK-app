import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/programme/programme_screen.dart';
import 'package:kp_sk_app/features/today/today_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

final _edition = ConferenceEdition.kp2027;

void main() {
  testWidgets(
    'before the conference Today shows a real date, not fixture sessions',
    (tester) async {
      final controller = ProgrammeController(
        [_activity(1, 'Future fixture', '10:00', '11:00')],
        _Store(),
        {},
        publicationStatus: () => true,
      );
      addTearDown(controller.dispose);
      final taps = <String>[];
      await tester.pumpWidget(
        _app(
          TodayScreen(
            edition: _edition,
            controller: controller,
            now: () => DateTime.utc(2027, 3, 3, 9),
            onAboutApp: () => taps.add('about'),
            onDismissNews: taps.add,
            onUpdates: () => taps.add('updates'),
          ),
        ),
      );
      expect(find.text('Knudepunkt 27'), findsOneWidget);
      expect(find.text('Going on now'), findsOneWidget);
      expect(find.text('Nothing is going on right now.'), findsOneWidget);
      expect(find.text('Coming up'), findsOneWidget);
      final nowY = tester.getTopLeft(find.text('Going on now')).dy;
      for (final shortcut in [
        find.text('Browse program'),
        find.byKey(const Key('today-schedule-shortcut')),
        find.byKey(const Key('today-map-shortcut')),
      ]) {
        expect(shortcut, findsNothing);
      }
      expect(find.textContaining('Star activities to build'), findsNothing);
      expect(
        tester.getBottomLeft(find.byKey(const Key('today-news-about'))).dy,
        lessThan(nowY),
      );
      expect(tester.getTopLeft(find.text('Coming up')).dy, greaterThan(nowY));
      const surfaces = ['today-now-surface', 'today-upcoming-surface'];
      for (final name in surfaces) {
        final finder = find.byKey(Key(name));
        final surface = tester.widget<Material>(finder);
        final shape = surface.shape! as RoundedRectangleBorder;
        expect(shape.borderRadius, BorderRadius.circular(12));
        expect(shape.side.style, BorderStyle.solid);
        expect(surface.clipBehavior, Clip.antiAlias);
        expect(
          find.descendant(
            of: finder,
            matching: find.byIcon(Icons.calendar_today_outlined),
          ),
          findsOneWidget,
        );
      }
      expect(find.textContaining('March 4, 2027'), findsOneWidget);
      expect(find.text('Future fixture'), findsNothing);
      expect(find.byType(ProgrammeActivityRow), findsNothing);
      expect(find.text('Prepare for the trip'), findsNothing);
      await tester.tap(find.byTooltip('Event updates'));
      await tester.tap(find.byKey(const Key('today-news-about')));
      expect(taps, ['updates', 'about']);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('after the final event date Today keeps both placeholders', (
    tester,
  ) async {
    final controller = ProgrammeController(
      [_activity(1, 'Past fixture', '10:00', '11:00')],
      _Store(),
      {},
      publicationStatus: () => true,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        TodayScreen(
          edition: _edition,
          controller: controller,
          now: () => DateTime.utc(2027, 3, 7, 23),
        ),
      ),
    );
    expect(find.text('Going on now'), findsOneWidget);
    expect(find.text('Knudepunkt has ended.'), findsOneWidget);
    expect(find.text('Coming up'), findsOneWidget);
    expect(find.text('There are no upcoming activities.'), findsOneWidget);
    expect(find.byType(ProgrammeActivityRow), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('welcome card actions fit narrow light and wide dark layouts', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = ProgrammeController([], _Store(), {});
    addTearDown(controller.dispose);
    String? dismissed;
    bool opened = false;
    for (final (width, large) in [(320.0, true), (920.0, false)]) {
      await tester.binding.setSurfaceSize(Size(width, 1240));
      tester.platformDispatcher.textScaleFactorTestValue = large ? 2 : 1;
      await tester.pumpWidget(
        _app(
          TodayScreen(
            edition: _edition,
            controller: controller,
            now: () => DateTime.utc(2027, 3, 3, 9),
            onAboutApp: () => opened = true,
            onDismissNews: (id) => dismissed = id,
          ),
          dark: !large,
        ),
      );
      await tester.pumpAndSettle();
      final close = find.byTooltip('Dismiss news');
      final title = find.text('Thanks for using the app!');
      final foreground = tester.widget<Text>(title).style!.color!;
      final surface = tester
          .widget<Card>(find.ancestor(of: title, matching: find.byType(Card)))
          .color!;
      final (light, dark) = large
          ? (surface, foreground)
          : (foreground, surface);
      expect(
        (light.computeLuminance() + .05) / (dark.computeLuminance() + .05),
        greaterThanOrEqualTo(4.5),
      );
      final about = find.byKey(const Key('today-news-about'));
      expect(find.text('App note'), findsOneWidget);
      expect(tester.getRect(about).height, greaterThanOrEqualTo(48));
      expect(tester.getRect(close).width, greaterThanOrEqualTo(48));
      expect(tester.getRect(close).height, greaterThanOrEqualTo(48));
      await tester.tap(close.hitTestable());
      expect(dismissed, 'welcome:kp-2027:v1');
      await tester.ensureVisible(about);
      await tester.pumpAndSettle();
      await tester.tap(about.hitTestable());
      expect(opened, isTrue);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('every running session and exactly the next local hour show', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _Store();
    final controller = ProgrammeController(
      [
        _activity(1, 'Halfway through', '10:00', '11:00'),
        _activity(2, 'Long carryover', '09:45', '10:45'),
        for (var n = 3; n < 7; n++)
          _activity(n, 'Concurrent $n', '10:00', '11:15'),
        _activity(7, 'Starts right now', '10:30', '10:55'),
        _activity(8, 'Already ended', '09:00', '10:30'),
        _activity(9, 'Later this hour', '10:45', '11:15'),
        _activity(10, 'Next hour first', '11:00', '12:00'),
        _activity(11, 'Next hour last', '11:59', '12:20'),
        _activity(12, 'Hour after next', '12:00', '13:00'),
        _activity(13, 'Invalid length', '10:00', '09:30'),
      ],
      store,
      {},
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        TodayScreen(
          edition: _edition,
          controller: controller,
          now: () => DateTime.utc(2027, 3, 5, 9, 30),
        ),
        dark: true,
      ),
    );
    expect(find.textContaining('10:30 CET'), findsOneWidget);
    expect(find.text('Going on now'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('11:00–11:59'), findsOneWidget);
    expect(find.byType(ProgrammeActivityRow), findsNWidgets(9));
    final nowSurface = find.byKey(const Key('today-now-surface'));
    final nextSurface = find.byKey(const Key('today-upcoming-surface'));
    expect(tester.getRect(nowSurface).left, closeTo(16, .01));
    expect(tester.getRect(nowSurface).right, closeTo(374, .01));
    expect(tester.getRect(nowSurface).left, tester.getRect(nextSurface).left);
    expect(tester.getRect(nowSurface).right, tester.getRect(nextSurface).right);
    expect(
      find.descendant(
        of: nowSurface,
        matching: find.byType(ProgrammeActivityRow),
      ),
      findsNWidgets(7),
    );
    expect(
      find.descendant(
        of: nextSurface,
        matching: find.byType(ProgrammeActivityRow),
      ),
      findsNWidgets(2),
    );
    for (final absent in [
      'Already ended',
      'Later this hour',
      'Hour after next',
      'Invalid length',
    ]) {
      expect(find.text(absent), findsNothing);
    }
    expect(
      _y(tester, 'Long carryover'),
      lessThan(_y(tester, 'Halfway through')),
    );
    expect(_y(tester, 'Starts right now'), lessThan(_y(tester, 'Coming up')));
    expect(_y(tester, 'Going on now'), lessThan(_y(tester, 'Next hour last')));
    final halfway = _row('Halfway through');
    final fill = find.descendant(
      of: halfway,
      matching: find.byKey(const Key('today-session-progress-fill')),
    );
    expect(
      tester.getSize(fill).width,
      closeTo(tester.getSize(halfway).width / 2, .01),
    );
    expect(tester.getRect(fill).left, tester.getRect(nowSurface).left);
    expect(
      find.descendant(
        of: halfway,
        matching: find.textContaining('50% elapsed'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _row('Next hour first'),
        matching: find.byKey(const Key('today-session-progress-fill')),
      ),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Save Halfway through'));
    await tester.pumpAndSettle();
    expect(store.ids, {'local#1'});
    await tester.tap(find.text('Halfway through'));
    await tester.pumpAndSettle();
    expect(find.text('Test description.'), findsOneWidget);
    expect(find.byTooltip('Remove from My Schedule'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('live Today rolls across the hour without manual refresh', (
    tester,
  ) async {
    final controller = ProgrammeController(
      [
        _activity(1, 'Finishes at eleven', '10:00', '11:00'),
        _activity(2, 'Begins at eleven', '11:00', '12:00'),
        _activity(3, 'Begins at noon', '12:00', '13:00'),
      ],
      _Store(),
      {},
    );
    addTearDown(controller.dispose);
    var now = DateTime.utc(2027, 3, 5, 9, 59, 57);
    await tester.pumpWidget(
      _app(
        TodayScreen(edition: _edition, controller: controller, now: () => now),
      ),
    );
    expect(find.text('Finishes at eleven'), findsOneWidget);
    expect(find.text('Begins at noon'), findsNothing);
    now = now.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Finishes at eleven'), findsNothing);
    expect(find.textContaining('0% elapsed'), findsOneWidget);
    expect(find.text('12:00–12:59'), findsOneWidget);
    expect(find.text('Begins at noon'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('publication and refresh fallbacks never invent sessions', (
    tester,
  ) async {
    var published = false;
    final controller = ProgrammeController(
      [_activity(1, 'Retained activity', '10:00', '11:00')],
      _Store(),
      {},
      publicationStatus: () => published,
      refreshProgramme: () async => throw StateError('offline'),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        TodayScreen(
          edition: _edition,
          controller: controller,
          now: () => DateTime.utc(2027, 3, 5, 9, 30),
        ),
      ),
    );
    expect(
      find.text('The schedule has not been published yet.'),
      findsOneWidget,
    );
    expect(find.text('Retained activity'), findsNothing);
    expect(find.text('Going on now'), findsOneWidget);
    expect(find.text('Coming up'), findsOneWidget);
    expect(find.text('There are no upcoming activities.'), findsOneWidget);
    published = true;
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(
      find.text('Could not refresh the program. Showing the saved copy.'),
      findsOneWidget,
    );
    expect(find.text('Retained activity'), findsOneWidget);
    expect(find.text('What works offline'), findsNothing);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Try again'))
          .onPressed,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the Programme clock and Refresh finish at the trailing edge', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = ProgrammeController(
      [_activity(1, 'Timed item', '10:00', '11:00')],
      _Store(),
      {},
      refreshProgramme: () async => [],
    );
    addTearDown(controller.dispose);
    for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
      await tester.binding.setSurfaceSize(Size(width, 800));
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(
        _app(
          ProgrammeScreen(
            edition: _edition,
            controller: controller,
            savedOnly: false,
            onViewChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final refresh = find.byTooltip('Refresh program');
      expect(find.text('Event local time'), findsNothing);
      final label = find.text('Last updated');
      final stamp = find.byKey(const Key('programme-last-fetch'));
      expect(
        tester.getTopLeft(stamp).dy,
        greaterThan(tester.getTopLeft(label).dy),
      );
      final group = find.byKey(const Key('programme-header-clock-controls'));
      expect(tester.getRect(group).right, closeTo(width - 16, .01));
      expect(tester.getRect(refresh).right, closeTo(width - 16, 4.01));
      expect(
        tester.getRect(label).right,
        lessThanOrEqualTo(tester.getRect(refresh).left),
      );
      expect(tester.takeException(), isNull);
    }
  });
}

double _y(WidgetTester tester, String label) =>
    tester.getTopLeft(find.text(label)).dy;

Finder _row(String title) => find.ancestor(
  of: find.text(title),
  matching: find.byType(ProgrammeActivityRow),
);

Widget _app(Widget screen, {bool dark = false}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: const [Locale('en')],
  theme: _edition.theme(
    dark ? Brightness.dark : Brightness.light,
    colourBlind: dark,
  ),
  home: Scaffold(body: screen),
);

Activity _activity(int id, String name, String start, String end) =>
    Activity.fromProgrammeItem(
      ProgrammeItem.fromJson({
        'id': id,
        'name': name,
        'description': 'Test description.',
        'area': {'name': 'Engineering', 'slug': 'engineering'},
        'format': {'name': 'Workshop', 'slug': 'workshop'},
        'sessions': [
          {
            'start': '2027-03-05T$start:00+01:00',
            'stop': '2027-03-05T$end:00+01:00',
            'location': 'Room A',
          },
        ],
      }),
      'local',
    );

class _Store implements SavedActivitiesStore {
  Set<String> ids = {};
  @override
  Future<Set<String>> read() async => ids;
  @override
  Future<void> write(Set<String> ids) async => this.ids = ids;
}
