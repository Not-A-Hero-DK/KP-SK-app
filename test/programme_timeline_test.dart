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
    final breakAt = tester.getTopLeft(eleven).dy - listTop;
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
