import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/programme/programme_screen.dart';
import 'package:kp_sk_app/l10n/conference_localizations.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a real room selection and date combine in the Stitch layout', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [
      _activity(1, 'Thursday in Hall B', [('2027-03-04', 'Hall B')]),
      _activity(2, 'Friday in Room Vega', [('2027-03-05', 'Room Vega')]),
    ];
    final controller = ProgrammeController(
      entries,
      _MemoryStore(),
      {},
      refreshProgramme: () async => entries,
    );
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('My schedule (0)'), findsOneWidget);
    final filter = find.byKey(const Key('programme-filter-button'));
    expect(find.text('All days'), findsNothing);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, 'All'), findsOneWidget);
    expect(find.text('SUN'), findsOneWidget);
    final roomPicker = find.byKey(const Key('programme-rooms-picker'));
    await tester.ensureVisible(roomPicker);
    await tester.tap(roomPicker);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Room Vega'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.text('Friday in Room Vega'), findsOneWidget);
    expect(find.text('Thursday in Hall B'), findsNothing);

    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'THU'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filter (2)'), findsOneWidget);
    expect(find.text('No matching activities'), findsOneWidget);
    expect(find.text('Friday in Room Vega'), findsNothing);
    await tester.tap(find.text('Clear all filters'));
    await tester.pumpAndSettle();
    expect(find.text('Thursday in Hall B'), findsOneWidget);
    expect(find.text('Friday in Room Vega'), findsOneWidget);
  });

  testWidgets('days can be combined, restored, and cleared with All', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [
      _activity(1, 'Thursday session', [('2027-03-04', 'Hall B')]),
      _activity(2, 'Friday session', [('2027-03-05', 'Hall B')]),
      _activity(3, 'Saturday session', [('2027-03-06', 'Hall B')]),
    ];
    final controller = ProgrammeController(entries, _MemoryStore(), {});
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    final filters = find.byKey(const Key('programme-filter-button'));
    final dayGrid = find.byKey(const Key('programme-day-filter'));
    Finder day(String label) => find.descendant(
      of: dayGrid,
      matching: find.widgetWithText(OutlinedButton, label),
    );
    Finder check(String label, IconData icon) =>
        find.descendant(of: day(label), matching: find.byIcon(icon));
    await tester.tap(filters);
    await tester.pumpAndSettle();
    expect(check('All', Icons.check_box), findsOneWidget);
    expect(check('THU', Icons.check_box_outline_blank), findsOneWidget);
    await tester.tap(day('THU'));
    await tester.tap(day('SAT'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filter (2)'), findsOneWidget);
    expect(find.text('Thursday session'), findsOneWidget);
    expect(find.text('Friday session'), findsNothing);
    expect(find.text('Saturday session'), findsOneWidget);
    await tester.tap(filters);
    await tester.pumpAndSettle();
    expect(check('SAT', Icons.check_box), findsOneWidget);
    expect(check('THU', Icons.check_box), findsOneWidget);
    await tester.tap(day('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.text('Friday session'), findsOneWidget);
    expect(find.byTooltip('Filter'), findsOneWidget);
  });

  testWidgets('compact filters stay aligned and find one of 25 rooms', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const areas = [
      'Recreational',
      'Operation',
      'Engineering',
      'Navigation',
      'Research',
    ];
    const formats = [
      'Presentation',
      'Panel',
      'Conversation',
      'Workshop',
      'Lab',
      'Room Party',
      'Miscellaneous',
    ];
    final entries = [
      for (var index = 0; index < 25; index++)
        _activity(
          index + 1,
          'Session $index',
          [('2027-03-05', 'Room ${index.toString().padLeft(2, '0')}')],
          area: areas[index % areas.length],
          format: formats[index % formats.length],
        ),
    ];
    final controller = ProgrammeController(entries, _MemoryStore(), {});
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    final filter = find.byKey(const Key('programme-filter-button'));
    await tester.tap(filter);
    await tester.pumpAndSettle();
    final dates = ['All', 'THU', 'FRI', 'SAT', 'SUN'];
    expect({
      for (final day in dates)
        tester.getRect(find.widgetWithText(OutlinedButton, day)).top,
    }, hasLength(1));

    for (final section in ['AREA', 'FORMAT']) {
      expect(
        tester.widget<Text>(find.text(section)).style?.fontWeight,
        FontWeight.w700,
      );
    }
    for (final label in [...areas, ...formats]) {
      final tile = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(tile.style?.textStyle?.resolve({})?.fontWeight, FontWeight.w700);
    }

    final areaChips = [
      for (final area in areas) find.byKey(ValueKey('programme-area:$area')),
    ];
    final before = {for (final chip in areaChips) chip: tester.getRect(chip)};
    expect(before.values.map((rect) => rect.top).toSet(), hasLength(2));
    for (final (index, chip) in areaChips.indexed) {
      final label = find.descendant(
        of: chip,
        matching: find.text(areas[index]),
      );
      expect(
        find.ancestor(of: label, matching: find.byType(FittedBox)),
        findsOneWidget,
      );
      await tester.tap(chip);
      await tester.pump();
      final pillBounds = tester.getRect(chip);
      final labelBounds = tester.getRect(label);
      expect(pillBounds, before[chip]);
      expect(labelBounds.left, greaterThanOrEqualTo(pillBounds.left + 5));
      expect(labelBounds.right, lessThanOrEqualTo(pillBounds.right - 5));
    }
    final formatChips = [
      for (final format in formats)
        find.byKey(ValueKey('programme-format:$format')),
    ];
    final formatPositions = {
      for (final chip in formatChips) chip: tester.getRect(chip),
    };
    expect(
      formatPositions.values.map((rect) => rect.top).toSet(),
      hasLength(3),
    );
    final workshop = find.byKey(const ValueKey('programme-format:Workshop'));
    await tester.tap(workshop);
    await tester.pumpAndSettle();
    for (final chip in formatChips) {
      expect(tester.getRect(chip), formatPositions[chip]);
    }
    await tester.tap(workshop);
    await tester.pumpAndSettle();

    final picker = find.byKey(const Key('programme-rooms-picker'));
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('programme-room-search'));
    await tester.enterText(search, 'no match');
    await tester.pumpAndSettle();
    expect(find.text('No matching rooms'), findsOneWidget);
    await tester.enterText(search, 'room 24');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('programme-room:Room 24')));
    await tester.pumpAndSettle();
    expect(find.text('1 selected').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    final grouping = find.byKey(const Key('programme-hour-grouping'));
    await tester.ensureVisible(grouping);
    await tester.tap(grouping);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Filter (6)'), findsOneWidget);
    expect(find.text('Session 24'), findsOneWidget);
    expect(find.text('Session 23'), findsNothing);
    final badge = tester.getRect(
      find.byKey(const Key('programme-filter-count')),
    );
    final button = tester.getRect(filter);
    expect(badge.center.dx, greaterThan(button.right - 10));
    expect(badge.center.dy, lessThan(button.top + 10));
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved conflicts and no-time groups fit narrow dark large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [
      _activity(1, 'Very long activity title for the narrow layout', [
        ('2027-03-05', 'A room'),
      ]),
      _activity(2, 'Larp session', [('2027-03-05', 'Another room')]),
      _activity(3, 'Unscheduled workshop', []),
    ];
    final controller = ProgrammeController(
      entries,
      _MemoryStore(),
      entries.map((item) => item.id).toSet(),
    );
    addTearDown(controller.dispose);
    await _mount(tester, controller, savedOnly: true, narrowDark: true);

    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Time overlap in My schedule'),
      160,
      scrollable: list,
    );
    expect(find.text('Time overlap in My schedule'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Unscheduled workshop'),
      160,
      scrollable: list,
    );
    expect(find.text('UNSCHEDULED FAVOURITES'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('official area tint and real ratings in English content', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [
      _activity(
        1,
        'Designing hopeful worlds',
        [('2027-03-05', 'Hall B')],
        ratings: {'complexity': 2, 'interaction': 1},
      ),
    ];
    final controller = ProgrammeController(
      entries,
      _MemoryStore(),
      {},
      refreshProgramme: () async => entries,
    );
    addTearDown(controller.dispose);

    for (final dark in [false, true]) {
      await _mount(tester, controller, dark: dark, locale: const Locale('da'));
      expect(find.text('Programmet vises på engelsk.'), findsOneWidget);
      final row = find.byType(ProgrammeActivityRow);
      Finder within(Finder target) =>
          find.descendant(of: row, matching: target);
      final surface = _rowWithFill(
        find.text('Designing hopeful worlds'),
        const Color(0xffc7e9c5),
      );
      expect(surface, findsOneWidget);
      expect(tester.getRect(surface).left, 0);
      expect(tester.getRect(surface).right, 390);
      expect(within(find.text('Engineering')), findsNothing);
      final start = tester.getCenter(
        within(find.textContaining(RegExp(r'^10[:.]00$'))),
      );
      final end = tester.getCenter(
        within(find.textContaining(RegExp(r'^11[:.]30$'))),
      );
      final title = tester.getCenter(find.text('Designing hopeful worlds'));
      final format = tester.getCenter(
        within(find.byIcon(Icons.handyman_outlined)),
      );
      final favourite = tester.getCenter(
        find.byKey(ValueKey('save-${entries.single.id}')),
      );
      expect(start.dx, closeTo(end.dx, 0.1));
      expect(end.dy, greaterThan(start.dy));
      double baseline(Finder finder) {
        final box = tester.renderObject<RenderParagraph>(
          find.descendant(of: finder, matching: find.byType(RichText)),
        );
        return box
            .localToGlobal(
              Offset(
                0,
                box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!,
              ),
            )
            .dy;
      }

      final titleText = find.text('Designing hopeful worlds');
      expect(
        baseline(within(find.textContaining(RegExp(r'^10[:.]00$')))),
        closeTo(baseline(titleText), 0.1),
      );
      expect(
        baseline(within(find.textContaining(RegExp(r'^11[:.]30$')))),
        closeTo(baseline(within(find.text('Hall B'))), 0.1),
      );
      expect(
        tester.getRect(titleText).right,
        greaterThan(tester.getRect(within(find.text('Workshop'))).left),
      );
      expect(title.dx, greaterThan(start.dx));
      expect(format.dy, greaterThan(title.dy));
      expect(format.dx, lessThan(favourite.dx));
      expect(
        tester.getRect(within(find.textContaining(RegExp(r'^10[:.]00$')))).left,
        greaterThanOrEqualTo(16),
      );
      expect(favourite.dx, lessThan(390 - 16));
      expect(within(find.text('Workshop')), findsOneWidget);
      await tester.tap(find.text('Designing hopeful worlds'));
      await tester.pumpAndSettle();
      final strings = lookupAppLocalizations(const Locale('da'));
      expect(find.text(strings.complexity(2)), findsOneWidget);
      expect(find.text(strings.interaction(1)), findsOneWidget);
      expect(find.byIcon(Icons.star_rounded), findsNothing);
      final complexity = find.byKey(const Key('programme-complexity-help'));
      final interaction = find.byKey(const Key('programme-interaction-help'));
      expect(
        tester.getTopLeft(complexity).dy,
        greaterThan(
          tester.getTopLeft(find.text('Designing hopeful worlds')).dy,
        ),
      );
      expect(
        tester.getCenter(find.text('Engineering')).dx,
        greaterThan(tester.getCenter(complexity).dx),
      );
      expect(tester.getSize(complexity).height, greaterThanOrEqualTo(48));
      await tester.tap(complexity);
      await tester.pumpAndSettle();
      expect(find.text(strings.programmeComplexityHelp), findsOneWidget);
      expect(find.text(strings.programmeComplexityLow), findsOneWidget);
      expect(find.text(strings.programmeComplexityHigh), findsOneWidget);
      Navigator.of(tester.element(find.byType(AlertDialog))).pop();
      await tester.pumpAndSettle();
      await tester.tap(interaction);
      await tester.pumpAndSettle();
      expect(find.text(strings.programmeInteractionHelp), findsOneWidget);
      expect(find.text(strings.programmeInteractionLow), findsOneWidget);
      expect(find.text(strings.programmeInteractionHigh), findsOneWidget);
      Navigator.of(tester.element(find.byType(AlertDialog))).pop();
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text(strings.complexity(2)))).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('chronological rows keep all five area fills in light and dark', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const palette = {
      'Recreational': Color(0xffddcce2),
      'Operation': Color(0xfff3b0b0),
      'Engineering': Color(0xffc7e9c5),
      'Navigation': Color(0xfff5eac1),
      'Research': Color(0xffc0d8e9),
    };
    final entries = [
      for (final (i, label) in palette.keys.indexed)
        _activity(
          i + 1,
          'Session ${i + 1}',
          [('2027-03-05', i.isEven ? 'A' : 'A particularly long room name')],
          area: label,
          areaSlug: i == 2 ? 'legacy-engineering' : null,
          format: i == 4 ? 'Miscellaneous' : 'Workshop',
        ),
    ];
    final controller = ProgrammeController(entries, _MemoryStore(), {});
    addTearDown(controller.dispose);

    for (final dark in [false, true]) {
      await _mount(tester, controller, dark: dark);
      for (final (i, entry) in palette.entries.indexed) {
        expect(
          _rowWithFill(find.text('Session ${i + 1}'), entry.value),
          findsOneWidget,
        );
        expect(find.text(entry.key), findsNothing);
      }
      final glyph = find.byKey(const Key('miscellaneous-format-glyph'));
      expect(glyph, findsOneWidget);
      expect(find.byIcon(Icons.more_horiz), findsNothing);
      expect(find.text('Miscellaneous'), findsOneWidget);

      await tester.tap(find.text('Session 5'));
      await tester.pumpAndSettle();
      expect(glyph, findsOneWidget);
      expect(
        _badgeWithFill(find.text('Research'), palette['Research']!),
        findsOneWidget,
      );
      Navigator.of(tester.element(glyph)).pop();
      await tester.pumpAndSettle();
    }
    await _mount(tester, controller, dark: true, colourBlind: true);
    for (final entry in palette.entries) {
      expect(find.text(entry.key), findsOneWidget);
      expect(_rowWithFill(find.text(entry.key), entry.value), findsOneWidget);
    }
    final glyphAndLabel = find.ancestor(
      of: find.text('Miscellaneous'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Row && widget.mainAxisSize == MainAxisSize.min,
      ),
    );
    expect(glyphAndLabel, findsOneWidget);
    expect(
      find.descendant(
        of: glyphAndLabel,
        matching: find.byKey(const Key('miscellaneous-format-glyph')),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('room list shares the row style without fabricated end times', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [
      _activity(1, 'Open-ended event', [
        ('2027-03-05', 'Hall B'),
      ], endClock: '10:00'),
    ];
    final controller = ProgrammeController(entries, _MemoryStore(), {
      entries.single.id,
    });
    addTearDown(controller.dispose);

    await _mount(tester, controller);
    const fill = Color(0xffc7e9c5);
    expect(_rowWithFill(find.text('Open-ended event'), fill), findsOneWidget);
    final row = find.byType(ProgrammeActivityRow);
    expect(
      find.descendant(of: row, matching: find.text('10:00')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('By room'),
        matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
      ),
    );
    await tester.pumpAndSettle();
    final roomSurface = _viewSurface(
      find.text('Open-ended event'),
      fill,
      'room-programme-row-surface',
    );
    expect(roomSurface, findsOneWidget);
    expect(tester.getSize(roomSurface).width, 390);
    expect(
      find.descendant(of: roomSurface, matching: find.text('10:00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: roomSurface, matching: find.text('Friday')),
      findsOneWidget,
    );
    expect(find.text('Hall B'), findsOneWidget);
    expect(_badgeWithFill(find.text('Engineering'), fill), findsNothing);

    await _mount(tester, controller, savedOnly: true);
    expect(find.text('Open-ended event'), findsOneWidget);
    expect(_rowWithFill(find.text('Open-ended event'), fill), findsNothing);
    expect(_badgeWithFill(find.text('Engineering'), fill), findsOneWidget);
  });

  test('optional programme ratings survive offline cache round-trip', () {
    final partial = _activity(
      3,
      'Example',
      [],
      ratings: {'complexity': 5, 'interaction': 6},
    ).programmeItem;
    final cached = ProgrammeItem.fromJson(partial.toPublicJson());
    expect(cached.complexity, 5);
    expect(cached.interaction, isNull);
    expect(_activity(4, 'Legacy item', []).programmeItem.complexity, isNull);
  });

  testWidgets(
    'large-text phone stacks timely room sections and labels filters',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final entries = [
        _activity(1, 'A long programme title fits and remains legible', [
          ('2027-03-05', 'Hall B'),
        ]),
        _activity(2, 'The same start time in another room', [
          ('2027-03-05', 'Room Vega'),
        ]),
      ];
      final controller = ProgrammeController(
        entries,
        _MemoryStore(),
        {},
        refreshProgramme: () async => entries,
      );
      addTearDown(controller.dispose);
      await _mount(tester, controller, narrowDark: true);
      expect(find.widgetWithText(OutlinedButton, 'Filter'), findsOneWidget);
      final compactTitle = tester.widget<Text>(find.text(entries.first.title));
      expect(compactTitle.maxLines, 1);
      expect(compactTitle.overflow, TextOverflow.ellipsis);
      expect(compactTitle.semanticsLabel, entries.first.title);
      await tester.tap(find.text(entries.first.title));
      await tester.pumpAndSettle();
      final detailTitle = tester.widget<Text>(find.text(entries.first.title));
      expect(detailTitle.maxLines, isNull);
      expect(find.byKey(const Key('programme-complexity-help')), findsNothing);
      expect(find.byKey(const Key('programme-interaction-help')), findsNothing);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.text(entries.first.title))).pop();
      await tester.pumpAndSettle();
      await _showTimetable(tester);
      final scroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('The same start time in another room'),
        180,
        scrollable: scroll,
      );
      expect(find.byType(DataTable), findsNothing);
      expect(
        tester.getTopLeft(find.text('Hall B')).dy,
        lessThan(tester.getTopLeft(find.text('Room Vega')).dy),
      );
      expect(find.text('10:00–11:30'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a phone requests landscape only while viewing the timetable', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.display.size = const Size(390, 844);
    tester.view.display.devicePixelRatio = 1;
    addTearDown(tester.view.display.resetSize);
    addTearDown(tester.view.display.resetDevicePixelRatio);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final requests = <List<Object?>>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        requests.add(List<Object?>.of(call.arguments as List));
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final controller = ProgrammeController(
      [
        _activity(1, 'Room one', [('2027-03-05', 'Hall B')]),
        _activity(2, 'Room two', [('2027-03-05', 'Room Vega')]),
      ],
      _MemoryStore(),
      {},
    );
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    expect(requests, isEmpty);
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Opens in landscape'), findsOneWidget);
    expect(find.byType(CheckedPopupMenuItem), findsNothing);
    await tester.tap(find.byKey(const Key('programme-view-timetable')));
    await tester.pumpAndSettle();
    final landscape = [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ];
    expect(requests, [landscape]);
    expect(
      find.text('Turn your phone sideways for the room grid.'),
      findsOneWidget,
    );
    await tester.binding.setSurfaceSize(const Size(600, 390));
    await tester.pumpAndSettle();
    expect(find.byType(DataTable), findsOneWidget);
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-rooms')));
    await tester.pumpAndSettle();
    expect(requests, [landscape, <Object?>[]]);
    await _showTimetable(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(requests, [landscape, <Object?>[], landscape, <Object?>[]]);
  });

  testWidgets(
    'phone timetable lists simultaneous starts before later sessions',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final entries = [
        _activity(1, 'First at ten', [('2027-03-05', 'Hall B')]),
        _activity(2, 'Second at ten', [
          ('2027-03-05', 'Room Vega'),
        ], area: 'Research'),
        _activity(3, 'Later back in Hall B', [
          ('2027-03-05', 'Hall B'),
        ], startClock: '11:00'),
      ];
      final controller = ProgrammeController(entries, _MemoryStore(), {});
      addTearDown(controller.dispose);
      await _mount(tester, controller, dark: true, colourBlind: true);
      await _showTimetable(tester);
      final first = find.text('First at ten');
      final second = find.text('Second at ten');
      final later = find.text('Later back in Hall B');
      expect(find.byType(DataTable), findsNothing);
      expect(tester.getCenter(first).dy, lessThan(tester.getCenter(second).dy));
      expect(tester.getCenter(second).dy, lessThan(tester.getCenter(later).dy));
      final cell = _viewSurface(
        second,
        const Color(0xffc0d8e9),
        'timetable-programme-cell-surface',
      );
      expect(cell, findsOneWidget);
      expect(
        find.descendant(of: cell, matching: find.text('Research')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cell, matching: find.text('Room Vega')),
        findsOneWidget,
      );
      expect(tester.widget<Text>(second).maxLines, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wide programme uses a toolbar, modal filters and parallel rooms',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(960, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final entries = [
        _activity(1, 'First session', [('2027-03-05', 'Hall B')]),
        _activity(2, 'Second session', [('2027-03-05', 'Room Vega')]),
      ];
      final controller = ProgrammeController(
        entries,
        _MemoryStore(),
        {},
        refreshProgramme: () async => entries,
      );
      addTearDown(controller.dispose);
      await _mount(tester, controller);
      expect(
        (tester.getCenter(find.text('My schedule (0)')).dy -
                tester.getCenter(find.byType(TextField)).dy)
            .abs(),
        lessThan(10),
      );
      await tester.tap(find.byKey(const Key('programme-filter-button')));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('programme-filter-panel'))).width,
        lessThan(960),
      );
      await tester.tap(find.text('Apply filters'));
      await tester.pumpAndSettle();
      await _showTimetable(tester);
      expect(find.byType(DataTable), findsOneWidget);
      expect(
        _viewSurface(
          find.text('First session'),
          const Color(0xffc7e9c5),
          'timetable-programme-cell-surface',
        ),
        findsOneWidget,
      );
      expect(
        tester.getCenter(find.text('First session')).dy,
        closeTo(tester.getCenter(find.text('Second session')).dy, 1),
      );
      expect(
        tester.getCenter(find.text('Hall B')).dx,
        lessThan(tester.getCenter(find.text('Room Vega')).dx),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the loading and failed refresh views show honest states', (
    tester,
  ) async {
    final completion = Completer<List<Activity>>();
    final controller = ProgrammeController(
      [],
      _MemoryStore(),
      {},
      refreshProgramme: () => completion.future,
    );
    addTearDown(controller.dispose);
    final loading = controller.refresh();
    await _mount(tester, controller);
    expect(find.text('Loading programme'), findsOneWidget);
    completion.completeError(StateError('offline'));
    await loading;
    await tester.pumpAndSettle();
    expect(find.text('Could not refresh programme'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('No published programme items yet'), findsNothing);
  });
}

Finder _rowWithFill(Finder title, Color colour) => find.ancestor(
  of: title,
  matching: find.byWidgetPredicate(
    (w) =>
        w is Material &&
        w.key == const ValueKey('chronological-programme-row-surface') &&
        w.color == colour,
  ),
);

Finder _viewSurface(Finder title, Color fill, String key) => find.ancestor(
  of: title,
  matching: find.byWidgetPredicate(
    (w) => w is Material && w.key == ValueKey(key) && w.color == fill,
  ),
);

Finder _badgeWithFill(Finder label, Color colour) => find.ancestor(
  of: label,
  matching: find.byWidgetPredicate(
    (w) =>
        w is DecoratedBox &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).color == colour,
  ),
);

Future<void> _showTimetable(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('programme-view-menu')));
  await tester.pumpAndSettle();
  await tester.tap(
    find.ancestor(
      of: find.text('Timetable'),
      matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _mount(
  WidgetTester tester,
  ProgrammeController controller, {
  bool savedOnly = false,
  bool narrowDark = false,
  bool dark = false,
  bool colourBlind = false,
  Locale locale = const Locale('en'),
}) async {
  final parent = ConferenceEdition.kp2027;
  await tester.pumpWidget(
    MaterialApp(
      theme: parent.theme(
        (narrowDark || dark) ? Brightness.dark : Brightness.light,
        colourBlind: narrowDark || colourBlind,
      ),
      localizationsDelegates: conferenceLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(narrowDark ? 2 : 1)),
        child: child!,
      ),
      home: Scaffold(
        body: ProgrammeScreen(
          edition: parent,
          controller: controller,
          savedOnly: savedOnly,
          onViewChanged: (_) {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Activity _activity(
  int id,
  String label,
  List<(String, String)> dates, {
  Map<String, int> ratings = const {},
  String area = 'Engineering',
  String? areaSlug,
  String format = 'Workshop',
  String startClock = '10:00',
  String endClock = '11:30',
}) => Activity.fromProgrammeItem(
  ProgrammeItem.fromJson({
    'id': id,
    'name': label,
    'description': 'A real fixture description.',
    'area': {'name': area, 'slug': areaSlug ?? area.toLowerCase()},
    ...ratings,
    'format': {'name': format},
    'sessions': [
      for (final (date, room) in dates)
        {
          'start': '${date}T$startClock:00+01:00',
          'stop': '${date}T$endClock:00+01:00',
          'location': room,
        },
    ],
  }),
  'https://stitch.example.test',
);

class _MemoryStore implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => {};

  @override
  Future<void> write(Set<String> ids) async {}
}
