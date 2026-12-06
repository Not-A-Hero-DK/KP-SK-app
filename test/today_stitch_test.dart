import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/today/today_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'before the conference, Browse precedes the one official event card',
    (tester) async {
      final controller = ProgrammeController([], _Store(), {});
      addTearDown(controller.dispose);
      final edition = ConferenceEdition.kp2027;
      await tester.pumpWidget(
        _app(
          edition,
          TodayScreen(
            edition: edition,
            controller: controller,
            now: () => DateTime.utc(2027, 3, 3, 9),
            onProgramme: () {},
            onGuide: () {},
            onMap: () {},
          ),
        ),
      );
      final display = tester.widget<Text>(find.text('Spaceship Knudepunkt'));
      expect(display.style?.fontFamily, StitchType.displayFamily);
      expect(find.textContaining('opens tomorrow'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Browse programme')).dy,
        lessThan(tester.getTopLeft(find.text('Knudepunkt 2027')).dy),
      );
    },
  );

  testWidgets(
    'during dark colour-blind mode Today shows real saved and running sessions',
    (tester) async {
      final edition = ConferenceEdition.kp2027;
      final controller = ProgrammeController(
        [
          _activity(1, 'Workshop in progress', 9),
          _activity(2, 'Saved roundtable', 10),
        ],
        _Store(),
        {'local#2'},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _app(
          edition,
          TodayScreen(
            edition: edition,
            controller: controller,
            now: () => DateTime.utc(2027, 3, 5, 8, 42),
            onProgramme: () {},
            onGuide: () {},
            onMap: () {},
          ),
          dark: true,
        ),
      );
      expect(find.text('Knudepunkt · Day 2'), findsOneWidget);
      expect(find.text('YOUR NEXT ACTIVITY · IN 18 MIN'), findsOneWidget);
      expect(find.text('Saved roundtable'), findsOneWidget);
      expect(find.text('Workshop in progress'), findsOneWidget);
      expect(find.textContaining('Organiser notice'), findsNothing);
      expect(
        Theme.of(tester.element(find.text('Happening now')))
            .colorScheme
            .primary,
        const Color(0xff88ccee),
      );
    },
  );
}

Widget _app(ConferenceEdition edition, Widget screen, {bool dark = false}) =>
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: const [Locale('en')],
      theme: edition.theme(
        dark ? Brightness.dark : Brightness.light,
        colourBlind: dark,
      ),
      home: Scaffold(body: screen),
    );

Activity _activity(int id, String name, int hour) {
  final time = hour.toString().padLeft(2, '0');
  return Activity.fromProgrammeItem(
    ProgrammeItem.fromJson({
      'id': id,
      'name': name,
      'description': 'Test description.',
      'area': {'name': 'Design'},
      'format': {'name': 'Workshop'},
      'sessions': [
        {
          'start': '2027-03-05T$time:00:00+01:00',
          'stop': '2027-03-05T$time:59:00+01:00',
          'location': 'Room A',
        },
      ],
    }),
    'local',
  );
}

class _Store implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => {};
  @override
  Future<void> write(Set<String> ids) async {}
}
