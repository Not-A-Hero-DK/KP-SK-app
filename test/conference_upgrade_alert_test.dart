import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_upgrade_alert.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('update dialog is readable and optional in both themes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final brightness in Brightness.values) {
      var updates = 0;
      final theme = ConferenceEdition.kp2027.theme(
        brightness,
        colourBlind: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => ConferenceUpdateDialog(
                    title: 'App update available',
                    message: 'A new version is available in the store.',
                    laterLabel: 'Later',
                    updateLabel: 'Update now',
                    onLater: () => Navigator.pop(dialogContext),
                    onUpdate: () {
                      updates++;
                      Navigator.pop(dialogContext);
                    },
                  ),
                ),
                child: const Text('Preview update'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Preview update'));
      await tester.pumpAndSettle();
      expect(find.text('App update available'), findsOneWidget);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.byType(ConferenceUpdateDialog), findsNothing);
      expect(updates, 0);
      await tester.tap(find.text('Preview update'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update now'));
      await tester.pumpAndSettle();
      expect(updates, 1);
      expect(tester.takeException(), isNull);
    }
  });
}
