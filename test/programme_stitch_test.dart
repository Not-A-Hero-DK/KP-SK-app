import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/programme/programme_screen.dart';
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
    expect(find.text('All dates'), findsOneWidget);
    expect(find.text('Thu 4 Mar'), findsOneWidget);
    expect(find.text('Fri 5 Mar'), findsOneWidget);

    await tester.tap(find.text('Filter programme'));
    await tester.pumpAndSettle();
    final roomFilter = find.widgetWithText(FilterChip, 'Room Vega');
    await tester.ensureVisible(roomFilter);
    await tester.tap(roomFilter);
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.text('Friday in Room Vega'), findsOneWidget);
    expect(find.text('Thursday in Hall B'), findsNothing);

    await tester.tap(find.text('Thu 4 Mar'));
    await tester.pumpAndSettle();
    expect(find.text('No matching activities'), findsOneWidget);
    expect(find.text('Friday in Room Vega'), findsNothing);
    await tester.tap(find.text('Clear all filters'));
    await tester.pumpAndSettle();
    expect(find.text('Thursday in Hall B'), findsOneWidget);
    expect(find.text('Friday in Room Vega'), findsOneWidget);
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

Future<void> _mount(
  WidgetTester tester,
  ProgrammeController controller, {
  bool savedOnly = false,
  bool narrowDark = false,
}) async {
  final parent = ConferenceEdition.kp2027;
  await tester.pumpWidget(
    MaterialApp(
      theme: parent.theme(
        narrowDark ? Brightness.dark : Brightness.light,
        colourBlind: narrowDark,
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: const [Locale('en')],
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

Activity _activity(int id, String label, List<(String, String)> dates) =>
    Activity.fromProgrammeItem(
      ProgrammeItem.fromJson({
        'id': id,
        'name': label,
        'description': 'A real fixture description.',
        'area': {'name': 'Design'},
        'format': {'name': 'Workshop'},
        'sessions': [
          for (final (date, room) in dates)
            {
              'start': '${date}T10:00:00+01:00',
              'stop': '${date}T11:30:00+01:00',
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
