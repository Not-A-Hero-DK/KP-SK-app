import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/app/space_artwork.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'standard and alternate controls and area labels retain text contrast',
    () {
      final edition = ConferenceEdition.kp2027;
      for (final brightness in Brightness.values) {
        for (final colourBlind in [false, true]) {
          final theme = edition.theme(brightness, colourBlind: colourBlind);
          final style = theme.filledButtonTheme.style!;
          for (final (states, color) in [
            (<WidgetState>{}, 0xffcc0000),
            ({WidgetState.hovered}, 0xffbd0000),
            ({WidgetState.pressed, WidgetState.hovered}, 0xffa80000),
            ({WidgetState.focused}, 0xffcc0000),
          ]) {
            final background = style.backgroundColor!.resolve(states)!;
            final foreground = style.foregroundColor!.resolve(states)!;
            final bg = background.computeLuminance();
            final fg = foreground.computeLuminance();
            final contrast =
                (math.max(bg, fg) + .05) / (math.min(bg, fg) + .05);
            if (colourBlind) {
              expect(background.toARGB32(), isNot(color));
              expect(foreground, theme.colorScheme.onPrimary);
              if (!states.contains(WidgetState.hovered) &&
                  !states.contains(WidgetState.pressed)) {
                expect(
                  background,
                  brightness == Brightness.dark
                      ? const Color(0xff88ccee)
                      : const Color(0xff004488),
                );
              }
            } else {
              expect(background.toARGB32(), color);
              expect(foreground, Colors.white);
            }
            expect(contrast, greaterThanOrEqualTo(4.5));
          }
          final disabled = {WidgetState.disabled, WidgetState.hovered};
          expect(
            style.backgroundColor!.resolve(disabled),
            theme.colorScheme.surfaceContainerHighest,
          );
          final focus = style.side!.resolve({WidgetState.focused})!;
          expect(focus.width, 3);
          expect(
            focus.color,
            colourBlind
                ? (brightness == Brightness.dark
                      ? const Color(0xffddaa33)
                      : const Color(0xff733b00))
                : brightness == Brightness.dark
                ? const Color(0xff7bb3e0)
                : const Color(0xff256292),
          );
          expect(
            theme.outlinedButtonTheme.style!.side!.resolve({
              WidgetState.focused,
            }),
            focus,
          );
          expect(
            style.side!.resolve({WidgetState.disabled, WidgetState.focused}),
            isNull,
          );
          if (!colourBlind) {
            expect(
              theme.navigationBarTheme.indicatorColor,
              isNot(style.backgroundColor!.resolve({})),
            );
          }
          final appearance = theme.extension<ConferenceAppearance>()!;
          final areaText = colourBlind
              ? theme.colorScheme.onSurface
              : ConferenceBrand.kp27.navy;
          for (final name in ConferenceBrand.kp27AreaTints.keys) {
            final bg = appearance
                .areaTint(name, brightness)!
                .computeLuminance();
            final fg = areaText.computeLuminance();
            expect(
              (math.max(bg, fg) + .05) / (math.min(bg, fg) + .05),
              greaterThanOrEqualTo(4.5),
            );
          }
          expect(edition.brand.red, const Color(0xffff0000));
          expect(
            theme.extension<ConferenceAppearance>()!.brand.areaTints,
            ConferenceBrand.kp27AreaTints,
          );
        }
      }
    },
  );

  testWidgets('the space artwork leaves actions usable at narrow widths', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 620));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final edition = ConferenceEdition.kp2027;
    var taps = 0;
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: edition.theme(brightness),
          home: Scaffold(
            body: SpaceBackdrop(
              brand: edition.brand,
              child: ListView(
                children: [
                  SpaceHero(
                    brand: edition.brand,
                    child: const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Knudepunkt 27',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: () => taps++,
                    child: const Text('Programme'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('conference-space-hero')), findsOneWidget);
      await tester.tap(find.text('Programme'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(taps, 2);
  });
}
