import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/programme/programme_screen.dart';
import 'package:kp_sk_app/features/programme/programme_session_status.dart';
import 'package:kp_sk_app/l10n/conference_localizations.dart';
import 'package:material_ui/material_ui.dart';

const _edition = ConferenceEdition(
  year: 2027,
  eventTimeOffset: Duration(hours: 1),
);
const _surfaceKey = ValueKey('timetable-programme-cell-surface');

void main() {
  test('venue midnight does not end a session; exact instant does', () {
    final session = _session(
      '2027-03-04T23:45:00+01:00',
      '2027-03-05T00:30:00+01:00',
    );
    expect(
      programmeSessionStatus(session, DateTime.utc(2027, 3, 4, 22, 44, 59)),
      ProgrammeSessionStatus.upcoming,
    );
    expect(
      programmeSessionStatus(session, DateTime.utc(2027, 3, 4, 22, 45)),
      ProgrammeSessionStatus.inProgress,
    );
    expect(
      programmeSessionStatus(session, DateTime.utc(2027, 3, 4, 23, 29, 59)),
      ProgrammeSessionStatus.inProgress,
    );
    expect(
      programmeSessionStatus(session, DateTime.utc(2027, 3, 4, 23, 30)),
      ProgrammeSessionStatus.ended,
    );
  });

  test('an aggregate is ended only when every known session ended', () {
    final first = _session(
      '2027-03-05T17:00:00+01:00',
      '2027-03-05T17:45:00+01:00',
    );
    final second = _session(
      '2027-03-05T19:00:00+01:00',
      '2027-03-05T19:45:00+01:00',
    );
    final unknown = _session(
      '2027-03-05T18:00:00+01:00',
      '2027-03-05T18:00:00+01:00',
    );
    final between = DateTime.utc(2027, 3, 5, 17, 15);
    final after = DateTime.utc(2027, 3, 5, 18, 45);
    expect(
      programmeActivityStatus([first, second], between),
      ProgrammeSessionStatus.upcoming,
    );
    expect(
      programmeActivityStatus([first, second], after),
      ProgrammeSessionStatus.ended,
    );
    expect(
      programmeActivityStatus([first, unknown], after),
      ProgrammeSessionStatus.unknown,
    );
    expect(programmeActivityStatus([], after), ProgrammeSessionStatus.unknown);
    expect(
      nextProgrammeStatusBoundary([first, second, unknown], between),
      second.start,
    );
    expect(
      nextProgrammeStatusBoundary([first, second, unknown], second.start),
      second.end,
    );
    expect(
      nextProgrammeStatusBoundary([first, second, unknown], after),
      isNull,
    );
  });

  testWidgets('Full Program updates a cached row at its start and end', (
    tester,
  ) async {
    final entry = _activity();
    var refreshes = 0;
    final controller = _controller(
      entry,
      refresh: () async {
        refreshes++;
        return [entry];
      },
    );
    addTearDown(controller.dispose);
    final epoch = tester.binding.clock.now();
    final start = entry.sessions.single.start;
    DateTime now() => start
        .subtract(const Duration(seconds: 1))
        .add(tester.binding.clock.now().difference(epoch));
    await tester.pumpWidget(_app(controller, now));

    expect(find.text('In progress'), findsNothing);
    expect(find.text('Ended'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('In progress'), findsOneWidget);
    await tester.pump(const Duration(minutes: 44, seconds: 59));
    expect(find.text('Ended'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ended'), findsOneWidget);
    expect(find.text('In progress'), findsNothing);
    expect(refreshes, 0);
    expect(
      tester
          .widget<Material>(
            find.byKey(const ValueKey('chronological-programme-row-surface')),
          )
          .color,
      _edition.theme(Brightness.light).colorScheme.surfaceContainerLow,
    );

    final star = find.byKey(ValueKey('save-${entry.id}'));
    await tester.tap(star);
    await tester.pumpAndSettle();
    expect(controller.isSaved(entry), isTrue);
    await tester.tap(find.text(entry.title));
    await tester.pumpAndSettle();
    expect(find.text('Details still available.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('My Schedule refreshes status on resume at large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(340, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entry = _activity();
    final controller = _controller(entry, saved: true);
    addTearDown(controller.dispose);
    var now = entry.sessions.single.start;
    await tester.pumpWidget(
      _app(controller, () => now, savedOnly: true, dark: true, scale: 2),
    );
    await tester.pumpAndSettle();
    final scheduleScroll = find
        .descendant(
          of: find.byKey(const PageStorageKey('programme-saved')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('In progress'),
      180,
      scrollable: scheduleScroll,
    );
    expect(find.text('In progress'), findsOneWidget);
    final lifecycle = tester.binding.handleAppLifecycleStateChanged;
    lifecycle(AppLifecycleState.inactive);
    lifecycle(AppLifecycleState.hidden);
    lifecycle(AppLifecycleState.paused);
    // Advance the clock without delivering a frame during the gap.
    now = entry.sessions.single.end;
    lifecycle(AppLifecycleState.hidden);
    lifecycle(AppLifecycleState.inactive);
    lifecycle(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Ended'), findsOneWidget);
    final star = tester.widget<IconButton>(
      find.byKey(ValueKey('save-${entry.id}')),
    );
    expect(star.isSelected, isTrue);
    expect(star.onPressed, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Timetable keeps a 45-minute cell, format and star on ending', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    final entry = _activity();
    final controller = _controller(entry, saved: true);
    addTearDown(controller.dispose);
    final start = entry.sessions.single.end.subtract(
      const Duration(seconds: 1),
    );
    final epoch = tester.binding.clock.now();
    DateTime now() => start.add(tester.binding.clock.now().difference(epoch));
    await tester.pumpWidget(
      _app(controller, now, layout: ProgrammeLayout.timetable, dark: true),
    );
    final cell = find.byKey(_surfaceKey);
    final before = tester.getSize(cell);
    expect(before.height, closeTo(57, .01));
    expect(
      find.bySemanticsLabel(RegExp(r'Engineering workshop.*In progress')),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getSize(cell), before);
    expect(
      find.descendant(of: cell, matching: find.byTooltip('Ended')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell, matching: find.text('Workshop')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell, matching: find.byIcon(Icons.star_rounded)),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'Engineering workshop.*Ended')),
      findsOneWidget,
    );
    await tester.tap(cell);
    await tester.pumpAndSettle();
    expect(find.text('Details still available.'), findsOneWidget);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

ProgrammeSession _session(String start, String stop) =>
    ProgrammeSession.fromJson({
      'start': start,
      'stop': stop,
      'location': 'Room A',
    });

Activity _activity() => Activity.fromProgrammeItem(
  ProgrammeItem.fromJson({
    'id': 42,
    'name': 'Engineering workshop',
    'description': 'Details still available.',
    'format': {'name': 'Workshop', 'slug': 'workshop'},
    'area': {'name': 'Engineering', 'slug': 'engineering'},
    'sessions': [
      {
        'start': '2027-03-05T17:00:00+01:00',
        'stop': '2027-03-05T17:45:00+01:00',
        'location': 'Room A',
      },
    ],
  }),
  'local',
);

ProgrammeController _controller(
  Activity entry, {
  bool saved = false,
  Future<List<Activity>> Function()? refresh,
}) => ProgrammeController(
  [entry],
  _Store(),
  {if (saved) entry.id},
  publicationStatus: () => true,
  refreshProgramme: refresh ?? () async => [entry],
);

Widget _app(
  ProgrammeController controller,
  DateTime Function() now, {
  ProgrammeLayout layout = ProgrammeLayout.list,
  bool savedOnly = false,
  bool dark = false,
  double scale = 1,
}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: conferenceLocalizationsDelegates,
  supportedLocales: const [Locale('en')],
  theme: _edition.theme(
    dark ? Brightness.dark : Brightness.light,
    colourBlind: dark,
  ),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(
    body: ProgrammeScreen(
      edition: _edition,
      controller: controller,
      savedOnly: savedOnly,
      onViewChanged: (_) {},
      preferredLayout: layout,
      now: now,
    ),
  ),
);

class _Store implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => {};

  @override
  Future<void> write(Set<String> ids) async {}
}
