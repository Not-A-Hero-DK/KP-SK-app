import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/programme/programme_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

const _edition = ConferenceEdition.kp2027;
const _timeline = PageStorageKey('programme-live-timeline');
const _boundary = Key('programme-past-events-divider');

void main() {
  testWidgets('Timetable keeps nights under the preceding programme day', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      _activity(1, 'Thursday evening', 4, '23:00', '23:45'),
      _activity(2, 'After midnight', 5, '00:15', '01:00'),
      _activity(3, 'Later than two', 5, '02:15', '03:00'),
      _activity(4, 'Friday breakfast', 5, '08:00', '08:45'),
      _activity(5, 'Before six', 5, '05:15', '06:00'),
    ]);
    addTearDown(controller.dispose);

    await tester.pumpWidget(_app(controller, () => DateTime.utc(2027, 3, 3)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-timetable')));
    await tester.pumpAndSettle();

    final thursday = find.byKey(ValueKey(DateTime.utc(2027, 3, 4)));
    final friday = find.byKey(ValueKey(DateTime.utc(2027, 3, 5)));
    expect(
      find.descendant(of: thursday, matching: find.text('After midnight')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: thursday, matching: find.text('Later than two')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: thursday, matching: find.text('06:00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: thursday, matching: find.text('Friday breakfast')),
      findsNothing,
    );
    expect(
      find.descendant(of: friday, matching: find.text('Friday breakfast')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('programme-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FRI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.text('After midnight'), findsNothing);
    expect(find.text('Later than two'), findsNothing);
    expect(find.text('Before six'), findsNothing);
    expect(find.text('Friday breakfast'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Timetable uses the actual first and last time on each day', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      _activity(1, 'Thursday briefing', 4, '09:15', '10:00'),
      _activity(2, 'Thursday closing', 4, '11:00', '11:45'),
      _activity(3, 'Friday morning', 5, '06:00', '06:45'),
    ]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller, () => DateTime.utc(2027, 3, 3)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-timetable')));
    await tester.pumpAndSettle();
    final thursday = find.byKey(ValueKey(DateTime.utc(2027, 3, 4)));
    final friday = find.byKey(ValueKey(DateTime.utc(2027, 3, 5)));
    Finder textIn(Finder day, String text) =>
        find.descendant(of: day, matching: find.text(text));
    expect(textIn(thursday, '09:00'), findsNothing);
    expect(textIn(thursday, '09:15'), findsOneWidget);
    expect(textIn(thursday, '11:45'), findsOneWidget);
    expect(textIn(thursday, '12:00'), findsNothing);
    expect(textIn(friday, '06:00'), findsOneWidget);
    expect(textIn(friday, 'Friday morning'), findsOneWidget);
  });

  testWidgets('Timetable uses the actual end time for a long session', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      _activity(1, 'The City That Woke Beneath Us', 5, '10:00', '16:45'),
      _activity(2, 'An evening party', 5, '20:00', '20:45'),
      _activity(3, 'A short follow-up', 5, '16:45', '17:30'),
    ]);
    addTearDown(controller.dispose);

    await tester.pumpWidget(_app(controller, () => DateTime.utc(2027, 3, 3)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('Timetable'),
        matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('The City That Woke Beneath Us'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'10:00\s*[-–]\s*16:45')),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((w) => w.data)
          .join(' | '),
    );
    final grid = find.byKey(const Key('programme-timetable-grid'));
    expect(grid, findsOneWidget);
    expect(
      find.descendant(of: grid, matching: find.text('10:15')),
      findsNothing,
    );
    expect(
      find.descendant(of: grid, matching: find.text('11:00')),
      findsOneWidget,
    );

    Finder slot(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byKey(const ValueKey('timetable-programme-cell-surface')),
    );
    final longBlock = tester.getRect(slot('The City That Woke Beneath Us'));
    final shortBlock = tester.getRect(slot('A short follow-up'));
    expect(shortBlock.height, closeTo(57, .01));
    final shortCard = slot('A short follow-up');
    expect(
      find.descendant(of: shortCard, matching: find.text('16:45–17:30')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: shortCard,
        matching: find.byIcon(Icons.handyman_outlined),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    final titleY = tester.getCenter(find.text('A short follow-up')).dy;
    final timeY = tester
        .getCenter(
          find.descendant(of: shortCard, matching: find.text('16:45–17:30')),
        )
        .dy;
    final badgeY = tester
        .getCenter(
          find.descendant(
            of: shortCard,
            matching: find.byType(ProgrammeFormatBadge),
          ),
        )
        .dy;
    expect(titleY, lessThan(timeY));
    expect(timeY, lessThan(badgeY));
    expect(longBlock.height / shortBlock.height, closeTo(9, .01));
    expect(longBlock.bottom, closeTo(shortBlock.top, .01));

    await tester.tap(find.text('The City That Woke Beneath Us'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'10:00[-–]16:45')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('a 15-minute timetable card still shows its time and format', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      _activity(1, 'Quick briefing', 5, '10:15', '10:30'),
    ]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller, () => DateTime.utc(2027, 3, 3)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-timetable')));
    await tester.pumpAndSettle();
    final cell = find.byKey(const ValueKey('timetable-programme-cell-surface'));
    expect(tester.getSize(cell).height, closeTo(56, .01));
    expect(
      find.descendant(of: cell, matching: find.text('Quick briefing')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell, matching: find.text('10:15–10:30')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell, matching: find.byIcon(Icons.handyman_outlined)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell, matching: find.byIcon(Icons.star_rounded)),
      findsNothing,
    );
    final originalSize = tester.getSize(cell);
    await controller.toggle(controller.activities.single);
    await tester.pumpAndSettle();
    final star = find.descendant(
      of: cell,
      matching: find.byIcon(Icons.star_rounded),
    );
    final bounds = tester.getRect(cell);
    final starBounds = tester.getRect(star);
    expect(tester.getSize(cell), originalSize);
    expect(bounds.right - starBounds.right, lessThanOrEqualTo(8));
    expect(bounds.bottom - starBounds.bottom, lessThanOrEqualTo(4));
    expect(starBounds.top, greaterThan(bounds.center.dy));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a published meal appears alongside activities in the calendar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dinner = Activity.fromProgrammeItem(
      ProgrammeItem.fromJson({
        'id': -1,
        'name': 'Thursday dinner',
        'description': '',
        'area': {'name': 'Meals', 'slug': 'meals'},
        'format': {'name': 'Meal', 'slug': 'meal'},
        'sessions': [
          {
            'id': -1,
            'start': '2027-03-04T18:00:00+01:00',
            'stop': '2027-03-04T20:00:00+01:00',
            'location': 'Kantine',
          },
        ],
      }),
      'local',
    );
    final controller = _controller([
      _activity(1, 'Welcome Ceremony', 4, '17:00', '18:00'),
      dinner,
      _activity(2, 'Getting aboard', 4, '20:00', '20:45'),
    ]);
    addTearDown(controller.dispose);

    await tester.pumpWidget(_app(controller, () => DateTime.utc(2027, 3, 3)));
    await tester.pumpAndSettle();
    expect(find.text('Thursday dinner').hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('Timetable'),
        matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kantine'), findsOneWidget);
    expect(find.text('Thursday dinner'), findsOneWidget);
    await tester.tap(find.text('Thursday dinner'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'18:00[-–]20:00')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('a long live programme opens at the exact finished boundary', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      for (var index = 0; index < 100; index++)
        _activity(index, 'Yesterday $index', 4, '17:00', '18:00'),
      _activity(100, 'Just finished', 5, '16:30', '17:00'),
      _activity(101, 'Still underway', 5, '16:00', '18:00'),
      _activity(102, 'Starting now', 5, '17:00', '18:00'),
      _activity(103, 'Starting later', 5, '17:45', '18:30'),
    ]);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _app(controller, () => DateTime.utc(2027, 3, 5, 16)),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(_timeline);
    final divider = find.byKey(_boundary);
    expect(divider.hitTestable(), findsOneWidget);
    expect(find.text('Past events').hitTestable(), findsOneWidget);
    expect(find.text('Still underway').hitTestable(), findsOneWidget);
    expect(find.text('Just finished').hitTestable(), findsNothing);
    expect(find.text('Yesterday 0').hitTestable(), findsNothing);
    expect(
      tester.getTopLeft(find.text('Still underway')).dy,
      lessThan(tester.getTopLeft(find.text('Starting now')).dy),
    );
    expect(tester.getTopLeft(divider).dy, tester.getTopLeft(list).dy);

    await tester.drag(list, const Offset(0, 130));
    await tester.pumpAndSettle();
    final finished = find.text('Just finished');
    expect(finished.hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(finished).dy,
      lessThan(tester.getTopLeft(divider).dy),
    );

    final oldPosition = tester.getTopLeft(divider).dy;
    await tester.pumpWidget(
      _app(controller, () => DateTime.utc(2027, 3, 5, 16, 1)),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(divider).dy, oldPosition);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows even one start and can hide all hourly separators', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      for (var index = 0; index < 3; index++)
        _activity(
          index,
          'Crowded $index',
          5,
          '17:$index'
              '0',
          '18:30',
        ),
      for (var index = 0; index < 1; index++)
        _activity(
          index + 4,
          'Sparse $index',
          5,
          '18:$index'
              '0',
          '19:30',
        ),
    ]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(controller, () => DateTime.utc(2027, 3, 5, 16)),
    );
    await tester.pumpAndSettle();
    final filter = find.byKey(const Key('programme-filter-button'));
    final dense = find.byKey(const ValueKey('programme-hour-heading-17:00'));
    expect(dense, findsOneWidget);
    expect(
      find.byKey(const ValueKey('programme-hour-heading-18:00')),
      findsOneWidget,
    );

    await tester.tap(filter);
    await tester.pumpAndSettle();
    final grouping = find.byKey(const Key('programme-hour-grouping'));
    await tester.ensureVisible(grouping);
    expect(find.text('Show hourly separators'), findsOneWidget);
    await tester.tap(grouping);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(dense, findsNothing);
    expect(find.text('Crowded 0').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Filter'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('sticky bars trade places as the programme scrolls both ways', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      for (var index = 0; index < 6; index++)
        _activity(index, 'Ten $index', 5, '10:00', '11:00'),
      for (var index = 0; index < 12; index++)
        _activity(8 + index, 'Eleven $index', 5, '11:00', '12:00'),
    ]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller, () => DateTime.utc(2027, 3, 3)));
    await tester.pumpAndSettle();
    final list = find.byKey(const PageStorageKey('programme-hour-list'));
    final scroll = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    final ten = find.byKey(const ValueKey('programme-hour-heading-10:00'));
    final eleven = find.byKey(const ValueKey('programme-hour-heading-11:00'));
    final listTop = tester.getTopLeft(list).dy;
    // The title band changes viewport size, not the scroll offset where the
    // next sticky hour enters. Find it first if initially outside the cache.
    for (var offset = 100.0; eleven.evaluate().isEmpty; offset += 100) {
      expect(offset, lessThan(scroll.maxScrollExtent));
      scroll.jumpTo(offset);
      await tester.pumpAndSettle();
    }
    final breakAt = scroll.pixels + tester.getTopLeft(eleven).dy - listTop;
    expect(tester.getSize(ten).width, 390);
    scroll.jumpTo(150);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(ten).dy, closeTo(listTop, 1));
    expect(tester.getTopLeft(eleven).dy, greaterThan(listTop + 40));
    scroll.jumpTo(breakAt - 12);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(ten).dy,
      closeTo(tester.getTopLeft(eleven).dy, 1),
    );
    scroll.jumpTo(breakAt + 30);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(eleven).dy, closeTo(listTop, 1));
    scroll.jumpTo(150);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(ten).dy, closeTo(listTop, 1));
  });

  testWidgets('the pinned hour identifies its day across a day change', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      for (var index = 0; index < 14; index++)
        _activity(index, 'Thursday session $index', 4, '17:00', '18:00'),
      for (var index = 0; index < 14; index++)
        _activity(20 + index, 'Friday session $index', 5, '17:00', '18:00'),
    ]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller, () => DateTime.utc(2027, 3, 3)));
    await tester.pumpAndSettle();
    final list = find.byKey(const PageStorageKey('programme-hour-list'));
    final scroll = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    final thursday = find.text('Thursday · 17:00');
    final friday = find.text('Friday · 17:00');
    final listTop = tester.getTopLeft(list).dy;
    scroll.jumpTo(150);
    await tester.pumpAndSettle();
    expect(
      tester
          .getTopLeft(
            find.ancestor(
              of: thursday,
              matching: find.byKey(
                const ValueKey('programme-hour-heading-17:00'),
              ),
            ),
          )
          .dy,
      closeTo(listTop, 1),
    );
    await tester.scrollUntilVisible(
      friday,
      140,
      scrollable: find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first,
    );
    scroll.jumpTo(scroll.pixels + 150);
    await tester.pumpAndSettle();
    expect(
      tester
          .getTopLeft(
            find.ancestor(
              of: friday,
              matching: find.byKey(
                const ValueKey('programme-hour-heading-17:00'),
              ),
            ),
          )
          .dy,
      closeTo(listTop, 1),
    );
    expect(thursday.hitTestable(), findsNothing);
    scroll.jumpTo(150);
    await tester.pumpAndSettle();
    expect(
      tester
          .getTopLeft(
            find.ancestor(
              of: thursday,
              matching: find.byKey(
                const ValueKey('programme-hour-heading-17:00'),
              ),
            ),
          )
          .dy,
      closeTo(listTop, 1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('past hour bars pin above the live anchor too', (tester) async {
    final controller = _controller([
      for (var index = 0; index < 12; index++)
        _activity(index, 'Earlier $index', 5, '10:00', '11:00'),
      _activity(13, 'Now', 5, '17:00', '18:00'),
    ]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(controller, () => DateTime.utc(2027, 3, 5, 16)),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(_timeline);
    final scroll = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    scroll.jumpTo(-200);
    await tester.pumpAndSettle();
    final ten = find.byKey(const ValueKey('programme-hour-heading-10:00'));
    expect(tester.getTopLeft(ten).dy, closeTo(tester.getTopLeft(list).dy, 1));
    expect(find.byKey(_boundary).hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('during the event, search retains focus without auto-anchoring', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      _activity(1, 'Thursday first', 4, '17:00', '18:00'),
      _activity(2, 'Friday second', 5, '17:00', '18:00'),
    ]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(controller, () => DateTime.utc(2027, 3, 5, 16)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(_boundary), findsOneWidget);
    final input = find.byType(TextField);
    await tester.tap(input);
    await tester.enterText(input, 'Thursday');
    // Simulate bottom insets reducing available content height.
    await tester.binding.setSurfaceSize(const Size(390, 420));
    await tester.pumpAndSettle();
    expect(find.byKey(_boundary), findsNothing);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    expect(find.text('Thursday first').hitTestable(), findsOneWidget);
    expect(find.text('Friday second'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('room and timetable views do not receive the live-list anchor', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _controller([
      _activity(1, 'Thursday first', 4, '17:00', '18:00'),
      _activity(2, 'Friday second', 5, '17:00', '18:00'),
    ]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(controller, () => DateTime.utc(2027, 3, 5, 16)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(_boundary), findsOneWidget);
    for (final label in ['By room', 'Timetable', 'List']) {
      await tester.tap(find.byKey(const Key('programme-view-menu')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(_boundary),
        label == 'List' ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('before the conference, the programme starts at its first day', (
    tester,
  ) async {
    final controller = _controller([
      _activity(1, 'Thursday first', 4, '17:00', '18:00'),
      _activity(2, 'Friday second', 5, '17:00', '18:00'),
    ]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(controller, () => DateTime.utc(2027, 3, 3, 16)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(_boundary), findsNothing);
    expect(find.text('Thursday first').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Widget _app(ProgrammeController controller, DateTime Function() now) =>
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: const [Locale('en')],
      theme: _edition.theme(Brightness.light, colourBlind: false),
      home: Scaffold(
        body: ProgrammeScreen(
          edition: _edition,
          controller: controller,
          savedOnly: false,
          onViewChanged: (_) {},
          now: now,
        ),
      ),
    );

ProgrammeController _controller(List<Activity> items) => ProgrammeController(
  items,
  _Store(),
  {},
  publicationStatus: () => true,
  refreshProgramme: () async => items,
);

Activity _activity(int id, String title, int day, String start, String end) =>
    Activity.fromProgrammeItem(
      ProgrammeItem.fromJson({
        'id': id,
        'name': title,
        'description': 'Test activity.',
        'format': {'name': 'Workshop', 'slug': 'workshop'},
        'area': {'name': 'Engineering', 'slug': 'engineering'},
        'sessions': [
          {
            'start':
                '2027-03-0$day'
                'T$start:00+01:00',
            'stop':
                '2027-03-0$day'
                'T$end:00+01:00',
            'location': 'Room A',
          },
        ],
      }),
      'local',
    );

class _Store implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => {};

  @override
  Future<void> write(Set<String> ids) async {}
}
