import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/programme/programme.dart';

void main() {
  testWidgets('the preview launches in English on a Danish device', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = [const Locale('da', 'DK')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await _start(tester, _MemoryStore());

    final browse = find.text('Browse programme');
    expect(browse, findsOneWidget);
    expect(Localizations.localeOf(tester.element(browse)), const Locale('en'));
  });

  testWidgets(
    'browse both events, inspect an activity and filter the programme',
    (tester) async {
      await _start(tester, _MemoryStore());

      expect(find.text('A Week in Copenhagen'), findsOneWidget);
      expect(find.text('Knudepunkt 2027'), findsOneWidget);
      await tester.tap(find.text('Browse programme'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, 'A Week'));
      await tester.pumpAndSettle();
      expect(find.text('Meet the Copenhagen larp community'), findsOneWidget);
      expect(find.text('Designing hopeful worlds'), findsNothing);

      await tester.tap(find.text('Meet the Copenhagen larp community'));
      await tester.pumpAndSettle();
      expect(find.text('17:00–18:00 · Denmark time (CET)'), findsOneWidget);
      expect(find.text('Interaction 3/5'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Knudepunkt'));
      await tester.enterText(find.byType(TextField), 'Room B');
      await tester.pumpAndSettle();
      expect(find.text('Making space for newcomers'), findsOneWidget);
      expect(find.text('Designing hopeful worlds'), findsNothing);
    },
  );

  testWidgets('saved activities survive a fresh launch and flag a clash', (
    tester,
  ) async {
    final store = _MemoryStore();
    await _start(tester, store);
    await tester.tap(find.text('Browse programme'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Knudepunkt'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('save-kp-hope')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-kp-newcomers')));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await _start(tester, store);
    await tester.tap(find.widgetWithText(NavigationDestination, 'My KP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My schedule'));
    await tester.pumpAndSettle();

    expect(find.text('Designing hopeful worlds'), findsOneWidget);
    expect(find.text('Making space for newcomers'), findsOneWidget);
    expect(find.text('Overlaps another saved activity'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('save-kp-newcomers')));
    await tester.pumpAndSettle();
    expect(find.text('Making space for newcomers'), findsNothing);
    expect(find.text('Overlaps another saved activity'), findsNothing);
  });

  testWidgets('main navigation fits a narrow device at large text size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 690));
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _launch(tester, _MemoryStore());

    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Event guide').hitTestable(), findsOneWidget);
    final credit = find.text('Developed by Mads Heimdal Thy · Not A Hero.');
    await tester.scrollUntilVisible(credit, 140);
    expect(credit, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _start(WidgetTester tester, SavedActivitiesStore store) async {
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await _launch(tester, store);
}

Future<void> _launch(WidgetTester tester, SavedActivitiesStore store) async {
  // The bundled asset is read by the engine outside the widget test clock.
  final activities = await tester.runAsync(loadPreviewProgramme);
  await tester.pumpWidget(
    ConferenceApp(store: store, loadProgramme: () async => activities!),
  );
  await tester.pumpAndSettle();
}

class _MemoryStore implements SavedActivitiesStore {
  Set<String> _saved = {};

  @override
  Future<Set<String>> read() async => Set.of(_saved);

  @override
  Future<void> write(Set<String> ids) async => _saved = Set.of(ids);
}
