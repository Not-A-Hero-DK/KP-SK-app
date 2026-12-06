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
            onProgramme: () => taps.add('programme'),
            onSavedProgramme: () {},
            onMap: () {},
            onUpdates: () => taps.add('updates'),
          ),
        ),
      );
      expect(find.text('Knudepunkt 27'), findsOneWidget);
      expect(find.text('Going on now'), findsOneWidget);
      expect(find.text('Nothing is going on right now.'), findsOneWidget);
      expect(find.text('Coming up'), findsOneWidget);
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
      await tester.tap(find.text('Browse programme'));
      expect(taps, ['updates', 'programme']);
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
          onProgramme: () {},
          onSavedProgramme: () {},
          onMap: () {},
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

  testWidgets('shortcuts stay separate and usable at large text', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = ProgrammeController([], _Store(), {});
    addTearDown(controller.dispose);
    String? opened;
    for (final (width, large) in [(320.0, true), (920.0, false)]) {
      await tester.binding.setSurfaceSize(Size(width, 1240));
      tester.platformDispatcher.textScaleFactorTestValue = large ? 2 : 1;
      await tester.pumpWidget(
        _app(
          TodayScreen(
            edition: _edition,
            controller: controller,
            now: () => DateTime.utc(2027, 3, 3, 9),
            onProgramme: () => opened = 'programme',
            onSavedProgramme: () => opened = 'saved',
            onMap: () => opened = 'map',
          ),
        ),
      );
      await tester.pumpAndSettle();
      final schedule = find.byKey(const Key('today-schedule-shortcut'));
      final map = find.byKey(const Key('today-map-shortcut'));
      final savedRect = tester.getRect(schedule);
      final mapRect = tester.getRect(map);
      if (large) {
        expect(savedRect.bottom, lessThan(mapRect.top));
      } else {
        expect(savedRect.top, mapRect.top);
        expect(savedRect.right, lessThan(mapRect.left));
      }
      await tester.ensureVisible(schedule);
      await tester.pumpAndSettle();
      await tester.tap(schedule.hitTestable());
      expect(opened, 'saved');
      await tester.ensureVisible(map);
      await tester.pumpAndSettle();
      await tester.tap(map.hitTestable());
      expect(opened, 'map');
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
          onProgramme: () {},
          onSavedProgramme: () {},
          onMap: () {},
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
    expect(
      _y(tester, 'Next hour last'),
      lessThan(_y(tester, 'Browse programme')),
    );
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
    expect(find.byTooltip('Remove from My schedule'), findsOneWidget);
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
        TodayScreen(
          edition: _edition,
          controller: controller,
          now: () => now,
          onProgramme: () {},
          onSavedProgramme: () {},
          onMap: () {},
        ),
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
          onProgramme: () {},
          onSavedProgramme: () {},
          onMap: () {},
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
      find.text('Could not refresh the programme. Showing the saved copy.'),
      findsOneWidget,
    );
    expect(find.text('Retained activity'), findsOneWidget);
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
      final refresh = find.byTooltip('Refresh programme');
      final label = find.text('Event local time');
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
