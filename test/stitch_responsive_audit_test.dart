import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'phone-first navigation remains usable at narrow and wide sizes',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final widths = [(320.0, 1.8), (390.0, 1.0), (1280.0, 1.0)];
      for (final (width, scale) in widths) {
        await tester.binding.setSurfaceSize(Size(width, 740));
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpWidget(
          ConferenceApp(key: ValueKey(width), store: _MemoryStore()),
        );
        await tester.pumpAndSettle();
        final nav = find.byType(NavigationBar);
        final destination = find.byType(NavigationDestination);
        final content = find.byKey(const Key('conference-content-width'));
        expect(tester.getSize(nav).width, width > 720 ? 720 : width);
        expect(tester.getSize(content).width, width > 960 ? 960 : width);
        for (final index in [1, 2, 3, 4, 0]) {
          await tester.tap(destination.at(index));
          await tester.pumpAndSettle();
          expect(tester.widget<NavigationBar>(nav).selectedIndex, index);
          final maxWidth = index <= 1 ? 960 : 720;
          expect(
            tester.getSize(content).width,
            width > maxWidth ? maxWidth : width,
          );
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
  testWidgets('phone-width Danish shortcuts and safety labels stay readable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    tester.platformDispatcher.localesTestValue = [const Locale('da', 'DK')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ConferenceApp(store: _MemoryStore()));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('today-map-shortcut')),
        matching: find.text('Kort'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byType(NavigationDestination).last);
    await tester.pumpAndSettle();
    final hosts = find.text('Tryghedsværter');
    final quiet = find.text('Stillerum');
    expect(tester.getTopLeft(hosts).dy, lessThan(tester.getTopLeft(quiet).dy));
    expect(tester.takeException(), isNull);
  });
}

class _MemoryStore implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => {};
  @override
  Future<void> write(Set<String> ids) async {}
}
