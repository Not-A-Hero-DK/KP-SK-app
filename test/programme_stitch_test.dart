import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/programme_load_failure.dart';
import 'package:kp_sk_app/features/calendar/calendar_export.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/programme/programme_screen.dart';
import 'package:kp_sk_app/l10n/conference_localizations.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('open public detail follows successful programme refreshes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final initial = _activity(1, 'Moving session', [
      ('2027-03-04', 'Old room'),
    ]);
    final moved = _activity(
      1,
      'Moving session',
      [('2027-03-04', 'New room')],
      startClock: '12:00',
      endClock: '13:30',
    );
    var entries = [initial];
    var fail = false;
    var published = true;
    final controller = ProgrammeController(
      entries,
      _MemoryStore(),
      {initial.id},
      refreshProgramme: () async {
        if (fail) throw StateError('offline');
        return entries;
      },
      publicationStatus: () => published,
    );
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    await tester.tap(find.text(initial.title));
    await tester.pumpAndSettle();
    expect(find.text('Old room'), findsOneWidget);

    entries = [moved];
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Old room'), findsNothing);
    expect(find.text('New room'), findsOneWidget);
    final export = tester.widget<CalendarExportButton>(
      find.byType(CalendarExportButton),
    );
    expect(export.activity.id, initial.id);
    expect(export.session!.start, moved.sessions.single.start);

    fail = true;
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('New room'), findsOneWidget);
    expect(
      find.text('Could not refresh the program. Showing the saved copy.'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(controller.isSaved(initial), isTrue);

    fail = false;
    published = false;
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('New room'), findsNothing);
    expect(find.byType(CalendarExportButton), findsNothing);
    expect(
      find.text('The schedule has not been published yet.'),
      findsOneWidget,
    );

    entries = [
      _activity(2, initial.title, [('2027-03-04', 'Wrong room')]),
    ];
    published = true;
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Wrong room'), findsNothing);
    expect(find.byKey(const Key('programme-detail-hero')), findsNothing);
    expect(
      find.text(
        'This activity is no longer available in the published program.',
      ),
      findsOneWidget,
    );
    expect(controller.isSaved(initial), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registered details never substitute other public sessions', (
    tester,
  ) async {
    final registered = _activity(1, 'Registered workshop', [
      ('2027-03-04', 'Allocated room'),
    ]);
    final public = _activity(1, 'Registered workshop', [
      ('2027-03-04', 'Allocated room'),
      ('2027-03-05', 'Other room'),
    ]);
    final controller = ProgrammeController(
      [public],
      _MemoryStore(),
      {},
      refreshProgramme: () async => [public],
    );
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    openActivityDetails(
      tester.element(find.byType(ProgrammeScreen)),
      registered,
      ConferenceEdition.kp2027,
      controller,
      followPublicProgramme: false,
    );
    await tester.pumpAndSettle();
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Allocated room'), findsOneWidget);
    expect(find.text('Other room'), findsNothing);
  });

  testWidgets('reports real timetable visibility without saving fallbacks', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 840));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [
      _activity(1, 'Thursday in Hall B', [('2027-03-04', 'Hall B')]),
    ];
    var published = false;
    final controller = ProgrammeController(
      entries,
      _MemoryStore(),
      {},
      refreshProgramme: () async => entries,
      publicationStatus: () => published,
    );
    addTearDown(controller.dispose);
    final visible = <bool>[];
    final selections = <ProgrammeLayout>[];

    Future<void> mount({bool savedOnly = false, bool active = true}) => _mount(
      tester,
      controller,
      savedOnly: savedOnly,
      programmeActive: active,
      preferredLayout: ProgrammeLayout.timetable,
      onLayoutChanged: selections.add,
      onTimetableChanged: visible.add,
    );
    final grid = find.byKey(const Key('programme-timetable-grid'));
    await mount();
    expect(visible, [false]);
    expect(grid, findsNothing);

    published = true;
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(grid, findsWidgets);
    expect(visible, [false, true]);

    final search = find.byType(TextField);
    await tester.enterText(search, 'no event has this name');
    await tester.pumpAndSettle();
    expect(grid, findsNothing);
    expect(visible.last, isFalse);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    expect(visible.last, isTrue);

    await mount(savedOnly: true);
    expect(visible.last, isFalse);
    await mount(active: false);
    expect(visible.last, isFalse);
    await mount();
    expect(visible.last, isTrue);
    expect(visible, [false, true, false, true, false, true]);
    expect(selections, isEmpty);
  });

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
    expect(find.text('Full program'), findsOneWidget);
    final fullTab = find.byKey(const Key('programme-tab-full'));
    final savedTab = find.byKey(const Key('programme-tab-saved'));
    ButtonStyle styleOf(Finder tab) => tester
        .widget<TextButton>(
          find.descendant(of: tab, matching: find.byType(TextButton)),
        )
        .style!;
    expect(tester.widget<Semantics>(fullTab).properties.selected, isTrue);
    expect(tester.widget<Semantics>(savedTab).properties.selected, isFalse);
    for (final tab in [fullTab, savedTab]) {
      expect(
        find.descendant(of: tab, matching: find.byIcon(Icons.check)),
        findsNothing,
      );
    }
    expect(
      styleOf(fullTab).backgroundColor?.resolve({}),
      isNot(styleOf(savedTab).backgroundColor?.resolve({})),
    );
    expect(
      styleOf(fullTab).textStyle?.resolve({})?.fontWeight,
      styleOf(savedTab).textStyle?.resolve({})?.fontWeight,
    );
    final fullText = find.text('Full program');
    final savedText = find.text('My Schedule (0)');
    expect(
      tester.widget<Text>(fullText).style?.decoration,
      TextDecoration.underline,
    );
    expect(
      tester.widget<Text>(savedText).style?.decoration,
      TextDecoration.none,
    );
    final tabsBefore = [tester.getRect(fullTab), tester.getRect(savedTab)];
    final sideBySide = tabsBefore.first.top == tabsBefore.last.top;
    expect(
      sideBySide
          ? tabsBefore.last.left - tabsBefore.first.right
          : tabsBefore.last.top - tabsBefore.first.bottom,
      8,
    );
    await _mount(tester, controller, savedOnly: true);
    expect(tester.widget<Semantics>(savedTab).properties.selected, isTrue);
    expect(
      tester.widget<Text>(savedText).style?.decoration,
      TextDecoration.underline,
    );
    expect(
      tester.widget<Text>(fullText).style?.decoration,
      TextDecoration.none,
    );
    expect([tester.getRect(fullTab), tester.getRect(savedTab)], tabsBefore);
    await _mount(tester, controller);
    expect(find.text('My Schedule (0)'), findsOneWidget);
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

  testWidgets('My Schedule reuses the Full Program list without hour bars', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repeated = _activity(1, 'Shared workshop', [
      ('2027-03-04', 'Bridge'),
      ('2027-03-05', 'Lab'),
    ]);
    final later = _activity(
      2,
      'Night games',
      [('2027-03-05', 'Observatory')],
      startClock: '00:15',
      endClock: '01:00',
    );
    final unsaved = _activity(3, 'Unstarred session', [
      ('2027-03-04', 'Workshop'),
    ]);
    final controller = ProgrammeController(
      [unsaved, repeated, later],
      _MemoryStore(),
      {repeated.id, later.id},
    );
    addTearDown(controller.dispose);

    final row = find.ancestor(
      of: find.text('Shared workshop').first,
      matching: find.byType(ProgrammeActivityRow),
    );
    final hourHeading = find.byKey(
      const ValueKey('programme-hour-heading-10:00'),
    );
    await _mount(tester, controller);
    expect(hourHeading, findsWidgets);
    final fullRow = tester.widget<ProgrammeActivityRow>(row);
    final dayStyle = tester.widget<Text>(find.text('THURSDAY')).style;

    await _mount(tester, controller, savedOnly: true);
    expect(hourHeading, findsNothing);
    expect(find.text('THURSDAY'), findsOneWidget);
    expect(find.text('FRIDAY'), findsOneWidget);
    expect(tester.widget<Text>(find.text('THURSDAY')).style, dayStyle);
    expect(find.text('Unstarred session'), findsNothing);
    final savedRow = tester.widget<ProgrammeActivityRow>(row);
    expect(savedRow.usesAreaColourRow, fullRow.usesAreaColourRow);
    expect(savedRow.contentPadding, fullRow.contentPadding);
    expect(
      find.descendant(of: row, matching: find.text('11:30')),
      findsOneWidget,
    );
    expect(find.text('Shared workshop'), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.text('Night games')).dy,
      lessThan(tester.getTopLeft(find.text('FRIDAY')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('320dp program rows fit the room and format beside the star', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final activity = _activity(1, 'Welcome Ceremony', [
      ('2027-03-04', 'Bridge'),
    ], format: 'Miscellaneous');
    final controller = ProgrammeController([activity], _MemoryStore(), {});
    addTearDown(controller.dispose);

    final star = find.byKey(ValueKey('save-${activity.id}'));
    final room = find.text('Bridge');
    final badge = find.text('Miscellaneous');
    Future<void> checkRow({required bool savedOnly}) async {
      await _mount(
        tester,
        controller,
        savedOnly: savedOnly,
        showBadgeText: true,
      );
      final roomRect = tester.getRect(room);
      final badgeRect = tester.getRect(badge);
      expect(badgeRect.top, lessThan(roomRect.bottom));
      expect(badgeRect.bottom, greaterThan(roomRect.top));
      expect(badgeRect.left, greaterThan(roomRect.right));
      expect(tester.getRect(star).right, 312);
      expect(tester.getSize(star).shortestSide, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    }

    await checkRow(savedOnly: false);
    await tester.tap(star);
    await tester.pumpAndSettle();
    expect(controller.isSaved(activity), isTrue);
    await checkRow(savedOnly: true);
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
      find.text('Time overlap in My Schedule'),
      160,
      scrollable: list,
    );
    expect(find.text('Time overlap in My Schedule'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Unscheduled workshop'),
      160,
      scrollable: list,
    );
    expect(find.text('UNSCHEDULED FAVORITES'), findsOneWidget);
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
      await _mount(
        tester,
        controller,
        dark: dark,
        showBadgeText: true,
        locale: const Locale('da'),
      );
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
      expect(find.text('Miscellaneous'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Tooltip && widget.message == 'Miscellaneous',
        ),
        findsOneWidget,
      );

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
    final alternate = ConferenceEdition.kp2027
        .theme(Brightness.dark, colourBlind: true)
        .extension<ConferenceAppearance>()!;
    for (final (i, entry) in palette.entries.indexed) {
      final title = find.text('Session ${i + 1}');
      expect(find.text(entry.key), findsNothing);
      expect(_rowWithFill(title, entry.value), findsNothing);
      expect(
        _rowWithFill(title, alternate.areaTint(entry.key, Brightness.dark)!),
        findsOneWidget,
      );
    }
    expect(find.text('Miscellaneous'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Tooltip && widget.message == 'Miscellaneous',
      ),
      findsOneWidget,
    );
    await _mount(
      tester,
      controller,
      dark: true,
      colourBlind: true,
      showBadgeText: true,
    );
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
    final savedSurface = _rowWithFill(find.text('Open-ended event'), fill);
    expect(savedSurface, findsOneWidget);
    expect(_badgeWithFill(find.text('Engineering'), fill), findsNothing);
    expect(
      find.descendant(of: savedSurface, matching: find.text('10:00')),
      findsOneWidget,
    );
  });

  testWidgets('meals use a cutlery badge without repeating their area', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1050, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [
      _activity(
        -5,
        'Thursday dinner',
        [('2027-03-04', 'Kantine')],
        area: 'Meals',
        format: 'Meal',
        startClock: '18:00',
        endClock: '20:00',
      ),
    ];
    final controller = ProgrammeController(entries, _MemoryStore(), {});
    addTearDown(controller.dispose);

    for (final alternate in [false, true]) {
      await _mount(
        tester,
        controller,
        colourBlind: alternate,
        showBadgeText: true,
      );
      expect(find.text('Meal'), findsOneWidget);
      expect(find.text('Meals'), findsNothing);
      expect(find.byIcon(Icons.restaurant_outlined), findsOneWidget);
      expect(find.byIcon(Icons.event_note_outlined), findsNothing);

      await tester.tap(find.text('Thursday dinner'));
      await tester.pumpAndSettle();
      expect(find.text('Meal'), findsOneWidget);
      expect(find.text('Meals'), findsNothing);
      expect(find.byIcon(Icons.restaurant_outlined), findsOneWidget);
      Navigator.of(tester.element(find.text('Meal'))).pop();
      await tester.pumpAndSettle();
    }

    await _showTimetable(tester);
    expect(find.text('Thursday dinner'), findsOneWidget);
    expect(find.text('Meals'), findsNothing);
    expect(find.byIcon(Icons.restaurant_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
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
      await _mount(tester, controller, narrowDark: true, showBadgeText: true);
      expect(find.widgetWithText(OutlinedButton, 'Filter'), findsOneWidget);
      final fullLabel = find.text('Full program');
      expect(tester.widget<Text>(fullLabel).maxLines, isNull);
      final programmeScroll = find.descendant(
        of: find.byKey(const PageStorageKey('programme-hour-list')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text(entries.first.title).hitTestable(),
        130,
        scrollable: programmeScroll,
      );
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

  testWidgets(
    'portrait timetable keeps rotation under user control and can dismiss its tip',
    (tester) async {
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
      expect(find.text('Sessions in a calendar grid'), findsOneWidget);
      expect(find.byIcon(Icons.calendar_month_outlined), findsOneWidget);
      expect(find.byType(CheckedPopupMenuItem), findsNothing);
      await tester.tap(find.byKey(const Key('programme-view-timetable')));
      await tester.pumpAndSettle();
      final tip = find.byKey(const Key('programme-rotate-tip'));
      expect(tip, findsOneWidget);
      expect(requests, isEmpty);
      await tester.tap(find.byKey(const Key('programme-hide-rotate-tip')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: tip, matching: find.byType(TextButton)),
      );
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(find.byKey(const Key('programme-timetable-grid')), findsOneWidget);
      await tester.tap(find.byKey(const Key('programme-view-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('programme-view-rooms')));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      await _showTimetable(tester);
      expect(tip, findsNothing);
      await tester.binding.setSurfaceSize(const Size(600, 390));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('programme-timetable-grid')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(requests, isEmpty);
    },
  );

  testWidgets(
    'phone timetable lists simultaneous starts before later sessions',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1100));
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
      await _mount(
        tester,
        controller,
        dark: true,
        colourBlind: true,
        textScale: 1.4,
      );
      await _showTimetable(tester);
      final first = find.text('First at ten');
      final second = find.text('Second at ten');
      final later = find.text('Later back in Hall B');
      expect(find.byType(DataTable), findsNothing);
      expect(tester.getCenter(first).dy, lessThan(tester.getCenter(second).dy));
      expect(tester.getCenter(second).dy, lessThan(tester.getCenter(later).dy));
      final cell = _viewSurface(
        second,
        ConferenceEdition.kp2027
            .theme(Brightness.dark, colourBlind: true)
            .extension<ConferenceAppearance>()!
            .areaTint('Research', Brightness.dark)!,
        'timetable-programme-cell-surface',
      );
      expect(cell, findsOneWidget);
      expect(
        find.descendant(of: cell, matching: find.text('Research')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: cell,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                (widget.properties.label?.contains('Research') ?? false),
          ),
        ),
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
        (tester.getCenter(find.text('My Schedule (0)')).dy -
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
      expect(find.byKey(const Key('programme-timetable-grid')), findsOneWidget);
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

  testWidgets('Timetable pins its date and room labels as both axes scroll', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(610, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [
      for (var index = 0; index < 6; index++)
        _activity(
          index + 1,
          'Long session $index',
          [('2027-03-05', 'Room $index')],
          startClock: '10:00',
          endClock: '23:00',
        ),
    ];
    final controller = ProgrammeController(entries, _MemoryStore(), {});
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    await _showTimetable(tester);
    final headings = find.byKey(const Key('programme-timetable-room-headings'));
    final date = find.textContaining('Room timetable');
    final time = find.descendant(of: headings, matching: find.text('Time'));
    final room = find.descendant(of: headings, matching: find.text('Room 1'));
    final body = find.text('Long session 1');
    expect(date, findsOneWidget);
    final dateBand = find.byKey(const Key('programme-timetable-date-band'));
    final dateBounds = tester.getRect(dateBand);
    final dateText = tester.getRect(date);
    expect(
      dateText.top - dateBounds.top,
      closeTo(dateBounds.bottom - dateText.bottom, .5),
    );
    expect(tester.getSize(headings).height, lessThan(52));
    expect(
      find.textContaining('Choose a day to compare sessions'),
      findsNothing,
    );
    final previousRoomX = tester.getTopLeft(room).dx;
    final previousBodyX = tester.getTopLeft(body).dx;
    final previousTimeX = tester.getTopLeft(time).dx;
    await tester.dragFrom(
      Offset(415, tester.getBottomLeft(headings).dy + 35),
      const Offset(-130, 0),
    );
    await tester.pumpAndSettle();
    final dx = tester.getTopLeft(room).dx - previousRoomX;
    expect(dx, lessThan(-40));
    expect(tester.getTopLeft(body).dx - previousBodyX, closeTo(dx, .5));
    expect(tester.getTopLeft(time).dx, previousTimeX);

    final timetable = find.byKey(const PageStorageKey('programme-timetable'));
    final scroll = tester
        .state<ScrollableState>(
          find
              .descendant(of: timetable, matching: find.byType(Scrollable))
              .first,
        )
        .position;
    // Scroll beyond the date's original position before measuring its pin.
    scroll.jumpTo(tester.getTopLeft(date).dy + 60);
    await tester.pumpAndSettle();
    final pinnedDateY = tester.getTopLeft(date).dy;
    final pinnedHeadingsY = tester.getTopLeft(headings).dy;
    expect(pinnedDateY, greaterThanOrEqualTo(0));
    expect(pinnedHeadingsY, greaterThan(pinnedDateY));
    await tester.dragFrom(const Offset(35, 560), const Offset(0, -140));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(date).dy, closeTo(pinnedDateY, .5));
    expect(tester.getTopLeft(headings).dy, closeTo(pinnedHeadingsY, .5));
    expect(tester.getTopLeft(room).dx, closeTo(previousRoomX + dx, .5));
    expect(tester.takeException(), isNull);
  });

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
    expect(find.text('Loading program'), findsOneWidget);
    completion.completeError(StateError('offline'));
    await loading;
    await tester.pumpAndSettle();
    expect(find.text('Could not refresh program'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('No published program items yet'), findsNothing);
  });

  for (final (
        locale,
        width,
        scale,
        offline,
        service,
        timeout,
        retry,
        unpublished,
      )
      in [
        (
          const Locale('en'),
          360.0,
          1.0,
          "You're offline. Connect to the internet to load the program.",
          'The program service is temporarily unavailable. Try again later.',
          'The request took too long. Try again.',
          'Try again',
          'The schedule has not been published yet.',
        ),
        (
          const Locale('da'),
          320.0,
          2.0,
          'Du er offline. Forbind til internettet for at hente programmet.',
          'Programmet kan ikke hentes lige nu. Prøv igen senere.',
          'Anmodningen tog for lang tid. Prøv igen.',
          'Prøv igen',
          'Programtiderne er ikke offentliggjort endnu.',
        ),
      ]) {
    testWidgets(
      'no-cache recovery distinguishes connection, server and timeout in ${locale.languageCode}',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var attempts = 0;
        bool? published;
        final controller = ProgrammeController(
          [],
          _MemoryStore(),
          {},
          refreshProgramme: () async {
            switch (attempts++) {
              case 0:
                throw ProgrammeLoadFailure.offline;
              case 1:
                throw ProgrammeLoadFailure.service;
              case 2:
                throw TimeoutException('synthetic timeout');
              default:
                published = false;
                return [];
            }
          },
          publicationStatus: () => published,
        );
        addTearDown(controller.dispose);
        await controller.refresh();
        await _mount(tester, controller, locale: locale, textScale: scale);
        for (final message in [offline, service, timeout]) {
          expect(find.text(message), findsOneWidget);
          expect(find.text(unpublished), findsNothing);
          expect(find.byType(AlertDialog), findsNothing);
          expect(tester.takeException(), isNull);
          final action = find.widgetWithText(OutlinedButton, retry);
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          await tester.tap(action);
          await tester.pumpAndSettle();
          expect(find.text(message), findsNothing);
        }
        expect(controller.loadFailed, isFalse);
        expect(find.text(unpublished), findsOneWidget);
        expect(find.text(retry), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('failed background refresh retains cached content and search', (
    tester,
  ) async {
    final entries = [
      _activity(1, 'Cached fixture', [('2027-03-04', 'Hall B')]),
      _activity(2, 'Filtered fixture', [('2027-03-05', 'Room Vega')]),
    ];
    var attempts = 0;
    final controller = ProgrammeController(
      entries,
      _MemoryStore(),
      {},
      refreshProgramme: () async {
        if (attempts++ < 2) throw ProgrammeLoadFailure.offline;
        return entries;
      },
    );
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    await tester.enterText(find.byType(TextField), 'Cached fixture');
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await controller.refresh();
      await tester.pumpAndSettle();
      expect(
        find.text('Could not refresh the program. Showing the saved copy.'),
        findsOneWidget,
      );
      expect(find.text('Cached fixture'), findsWidgets);
      expect(find.text('Filtered fixture'), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    }
    final retry = find.widgetWithText(TextButton, 'Try again');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(
      find.text('Could not refresh the program. Showing the saved copy.'),
      findsNothing,
    );
    expect(find.text('Cached fixture'), findsWidgets);
    expect(find.text('Filtered fixture'), findsNothing);
    expect(controller.loadFailed, isFalse);
  });

  testWidgets('320dp program update uses one line for weekday and time', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final font = FontLoader(StitchType.textFamily)
        ..addFont(rootBundle.load('assets/fonts/Montserrat.ttf'));
      await font.load();
    });
    await tester.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = ProgrammeController(
      [],
      _MemoryStore(),
      {},
      refreshProgramme: () async => [],
      cacheTimestamp: () => DateTime.utc(2027, 3, 4, 15, 30),
    );
    addTearDown(controller.dispose);

    final stamp = find.byKey(const Key('programme-last-fetch'));
    void expectSingleLine(String value) {
      final paragraph = tester.renderObject<RenderParagraph>(stamp);
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: value.length),
      );
      expect(boxes, isNotEmpty);
      expect(boxes.map((box) => box.top).toSet(), hasLength(1));
      expect(tester.takeException(), isNull);
    }

    await _mount(tester, controller);
    const english = 'Thu 4:30\u00a0PM';
    expect(tester.widget<Text>(stamp).data, english);
    expectSingleLine(english);

    await _mount(tester, controller, locale: const Locale('da'));
    final danish = tester.widget<Text>(stamp).data!;
    expect(danish, matches(RegExp(r'^tors[.]? 16[.:]30$')));
    expectSingleLine(danish);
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
  final menu = find.byKey(const Key('programme-view-menu'));
  await tester.ensureVisible(menu);
  await tester.pumpAndSettle();
  await tester.tap(menu);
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
  double? textScale,
  bool dark = false,
  bool colourBlind = false,
  bool showBadgeText = false,
  Locale locale = const Locale('en'),
  bool programmeActive = true,
  ProgrammeLayout? preferredLayout,
  ValueChanged<ProgrammeLayout>? onLayoutChanged,
  ValueChanged<bool>? onTimetableChanged,
}) async {
  final parent = ConferenceEdition.kp2027;
  await tester.pumpWidget(
    MaterialApp(
      theme: parent.theme(
        (narrowDark || dark) ? Brightness.dark : Brightness.light,
        colourBlind: narrowDark || colourBlind,
        showBadgeText: showBadgeText,
      ),
      localizationsDelegates: conferenceLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale ?? (narrowDark ? 2 : 1)),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: ProgrammeScreen(
          edition: parent,
          controller: controller,
          savedOnly: savedOnly,
          active: programmeActive,
          preferredLayout: preferredLayout,
          onLayoutChanged: onLayoutChanged,
          onTimetableChanged: onTimetableChanged,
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
