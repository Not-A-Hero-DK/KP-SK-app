import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';
import 'package:kp_sk_app/features/reminders/programme_reminder_scheduler.dart';
import 'package:kp_sk_app/l10n/conference_localizations.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('permissions, settings link and local test work at large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final driver = _TestDriver();
    final scheduler = ProgrammeReminderScheduler(driver: driver);
    final prefs = ValueNotifier(const AppPreferences());
    addTearDown(prefs.dispose);
    await tester.pumpWidget(_app(prefs, scheduler));

    final scroll = find.byType(Scrollable).first;
    final testing = find.byKey(
      const Key('settings-notification-testing-panel'),
    );
    final row = find.descendant(
      of: testing,
      matching: find.byKey(const Key('test-programme-reminder')),
    );
    final enable = find.text('Allow notifications');
    final offline = find.text('Offline downloads');
    double position() => tester.state<ScrollableState>(scroll).position.pixels;
    await tester.dragUntilVisible(
      offline.hitTestable(),
      scroll,
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    final offlineOffset = position();
    await tester.dragUntilVisible(
      enable.hitTestable(),
      scroll,
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: testing, matching: find.text('Notification Testing')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: testing,
        matching: find.text('Notifications are not allowed on this device.'),
      ),
      findsOneWidget,
    );
    expect(position(), greaterThan(offlineOffset));
    expect(tester.widget<OutlinedButton>(row).onPressed, isNull);
    expect(driver.requests, 0);
    expect(driver.tests, isEmpty);
    await tester.tap(enable.hitTestable());
    await tester.pumpAndSettle();
    expect(driver.requests, 1);
    expect(
      find.text('Notifications are allowed on this device.'),
      findsOneWidget,
    );

    await tester.dragUntilVisible(
      row.hitTestable(),
      scroll,
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    await tester.tap(row.hitTestable());
    await tester.pumpAndSettle();
    expect(driver.tests.single.title, 'Bridge transmission');
    expect(driver.tests.single.body, contains('This is a test.'));
    expect(driver.tests.single.channel, 'Program reminders');
    expect(find.text('Test reminder sent to this device.'), findsOneWidget);
    expect(prefs.value.reminderLeadMinutes, 15);
    expect(driver.requests, 1);

    // Let the test-reminder confirmation leave the viewport before opening
    // another action in the bottom card, as on a narrow phone.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Per-channel blocking must be reported after returning to the app.
    driver.channel = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(
      find.text('Program reminders are turned off in your phone’s settings.'),
      findsOneWidget,
    );
    expect(tester.widget<OutlinedButton>(row).onPressed, isNull);
    final system = find.descendant(
      of: testing,
      matching: find.text('Open notification settings'),
    );
    expect(system, findsOneWidget);
    await Scrollable.ensureVisible(tester.element(system), alignment: .45);
    await tester.pumpAndSettle();
    expect(system.hitTestable(), findsOneWidget);
    await tester.tap(system.hitTestable());
    await tester.pumpAndSettle();
    expect(driver.openedSettings, [true]);

    expect(find.text('Event updates'), findsNothing);
    final publicPush = find.byKey(const Key('public-event-notifications'));
    await tester.dragUntilVisible(
      publicPush.hitTestable(),
      scroll,
      const Offset(0, 120),
    );
    expect(
      tester
          .widget<Switch>(
            find.descendant(of: publicPush, matching: find.byType(Switch)),
          )
          .onChanged,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('unsupported devices get an honest preview, never a fake send', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1250));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final driver = _TestDriver(native: false);
    final prefs = ValueNotifier(const AppPreferences());
    addTearDown(prefs.dispose);
    await tester.pumpWidget(
      _app(prefs, ProgrammeReminderScheduler(driver: driver)),
    );
    await tester.pumpAndSettle();
    final test = find.byKey(const Key('test-programme-reminder'));
    await tester.dragUntilVisible(
      test.hitTestable(),
      find.byType(Scrollable).first,
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(test.hitTestable());
    await tester.pumpAndSettle();
    final preview = find.byType(AlertDialog);
    expect(
      find.descendant(of: preview, matching: find.text('Bridge transmission')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: preview,
        matching: find.textContaining('cannot send device notifications'),
      ),
      findsOneWidget,
    );
    expect(find.text('Test reminder sent to this device.'), findsNothing);
    expect(driver.tests, isEmpty);
    expect(driver.requests, 0);
  });

  testWidgets('language checkmark is only shown inside the open menu', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1250));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = ValueNotifier(const AppPreferences());
    addTearDown(prefs.dispose);
    final driver = _TestDriver();
    final scheduler = ProgrammeReminderScheduler(driver: driver);
    await tester.pumpWidget(_app(prefs, scheduler));
    await tester.pumpAndSettle();
    final dropdown = find.byKey(const Key('app-language-dropdown'));
    await tester.scrollUntilVisible(dropdown, 120);
    final selected = find.descendant(
      of: dropdown,
      matching: find.byIcon(Icons.check),
    );
    expect(selected, findsNothing);
    expect(
      find.descendant(of: dropdown, matching: find.text('English')),
      findsOneWidget,
    );
    await tester.tap(dropdown);
    await tester.pumpAndSettle();

    Finder menuItem(String label) =>
        find.widgetWithText(DropdownMenuItem<String>, label);
    Finder menuCheck(String label) => find.descendant(
      of: menuItem(label),
      matching: find.byIcon(Icons.check),
    );
    expect(menuCheck('English'), findsOneWidget);
    expect(menuCheck('Dansk'), findsNothing);
    await tester.tap(menuItem('Dansk'));
    await tester.pumpAndSettle();
    expect(prefs.value.languageCode, 'da');
    expect(selected, findsNothing);
    expect(
      find.descendant(of: dropdown, matching: find.text('Dansk')),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    prefs.value = AppPreferences.fromJson(prefs.value.toJson());
    await tester.pumpWidget(_app(prefs, scheduler));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(dropdown, 120);
    expect(selected, findsNothing);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    expect(menuCheck('Dansk'), findsOneWidget);
    expect(menuCheck('English'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(selected, findsNothing);
  });

  test('reminder and download preferences survive edits and storage', () {
    final initial = AppPreferences.fromJson({});
    expect(initial.allowMobileDownloads, isFalse);
    expect(initial.reminderLeadMinutes, 15);
    expect(const AppPreferences().reminderLeadMinutes, 15);
    final edited = initial
        .copyWith(allowMobileDownloads: true)
        .withReminderLead(90)
        .withLanguage('da')
        .copyWith(themeMode: ThemeMode.dark);
    final restored = AppPreferences.fromJson(edited.toJson());
    expect(restored.allowMobileDownloads, isTrue);
    expect(restored.reminderLeadMinutes, 90);
    expect(restored.languageCode, 'da');
    expect(restored.themeMode, ThemeMode.dark);
    final off = restored.withReminderLead(0);
    expect(off.reminderLeadMinutes, isNull);
    expect(AppPreferences.fromJson(off.toJson()).reminderLeadMinutes, isNull);
    expect(
      AppPreferences.fromJson({'reminderLeadMinutes': 23}).reminderLeadMinutes,
      isNull,
    );
  });

  testWidgets(
    'mobile data is opt-in and reminders ask permission only when enabled',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1250));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final prefs = ValueNotifier(const AppPreferences());
      addTearDown(prefs.dispose);
      var requests = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: conferenceLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(
            preferences: prefs,
            onChanged: (next) async {
              prefs.value = next;
              return true;
            },
            showDownloads: () {},
            requestReminderPermission: () async {
              requests++;
              return true;
            },
          ),
        ),
      );
      final list = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      final group = find.byKey(const Key('settings-preferences-panel'));
      final mobile = find.descendant(
        of: group,
        matching: find.byKey(const Key('allow-mobile-downloads')),
      );
      await tester.scrollUntilVisible(mobile, 140, scrollable: list);
      final mobileSwitch = find.descendant(
        of: mobile,
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(mobileSwitch).value, isFalse);
      await tester.tap(mobile);
      await tester.pumpAndSettle();
      expect(prefs.value.allowMobileDownloads, isTrue);
      expect(requests, 0);
      final reminders = find.descendant(
        of: group,
        matching: find.byKey(const Key('programme-reminder-lead')),
      );
      await tester.scrollUntilVisible(reminders, 140, scrollable: list);
      await tester.pumpAndSettle();
      expect(tester.widget<DropdownButton<int>>(reminders).value, 15);
      final strings = AppLocalizations.of(tester.element(reminders))!;
      final mobileTitle = find.text(strings.allowMobileDownloads);
      final mobileDescription = find.text(strings.allowMobileDownloadsHint);
      expect(
        tester.getCenter(mobileTitle).dy,
        closeTo(tester.getCenter(mobileSwitch).dy, 1),
      );
      expect(
        tester.getTopRight(mobileSwitch).dx,
        tester.getTopRight(reminders).dx,
      );
      expect(
        tester.getBottomLeft(mobileSwitch).dy,
        lessThanOrEqualTo(tester.getTopLeft(mobileDescription).dy),
      );
      final reminderTitle = find.text(strings.programmeReminders);
      final reminderHint = find.text(strings.programmeReminderLead);
      expect(
        tester.getCenter(reminderTitle).dy,
        closeTo(tester.getCenter(reminders).dy, 1),
      );
      expect(
        tester.getBottomLeft(reminders).dy,
        lessThan(tester.getTopLeft(reminderHint).dy),
      );
      final languageTitle = find.text(strings.languagePreference);
      final languageDropdown = find.byKey(const Key('app-language-dropdown'));
      final languageHint = find.text(strings.programmeEnglishNotice);
      final badge = find.descendant(
        of: group,
        matching: find.byKey(const Key('show-badge-text')),
      );
      final publicPush = find.descendant(
        of: group,
        matching: find.byKey(const Key('public-event-notifications')),
      );
      expect(
        tester.getTopLeft(badge).dy,
        lessThan(tester.getTopLeft(mobile).dy),
      );
      expect(
        tester.getTopLeft(mobile).dy,
        lessThan(tester.getTopLeft(publicPush).dy),
      );
      expect(
        tester.getTopLeft(publicPush).dy,
        lessThan(tester.getTopLeft(languageDropdown).dy),
      );
      expect(
        tester.getTopLeft(languageDropdown).dy,
        lessThan(tester.getTopLeft(reminders).dy),
      );
      expect(
        tester.getCenter(languageTitle).dy,
        closeTo(tester.getCenter(languageDropdown).dy, 1),
      );
      expect(
        tester.widget<Text>(reminderHint).style,
        tester.widget<Text>(languageHint).style,
      );
      expect(
        tester.widget<Text>(mobileDescription).style,
        tester.widget<Text>(languageHint).style,
      );
      expect(requests, 0);
      await tester.tap(reminders);
      await tester.pumpAndSettle();
      final longLead = find.text('1 h 30 min').last;
      await tester.ensureVisible(longLead);
      await tester.tap(longLead);
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(prefs.value.reminderLeadMinutes, 90);
      await tester.tap(reminders);
      await tester.pumpAndSettle();
      final off = find.text('Off').last;
      await tester.ensureVisible(off);
      await tester.tap(off);
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(prefs.value.reminderLeadMinutes, isNull);
    },
  );
}

Widget _app(
  ValueNotifier<AppPreferences> prefs,
  ProgrammeReminderScheduler scheduler,
) => MaterialApp(
  localizationsDelegates: conferenceLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: SettingsScreen(
    preferences: prefs,
    onChanged: (next) async {
      prefs.value = next;
      return true;
    },
    showDownloads: () {},
    requestReminderPermission: scheduler.supported
        ? scheduler.requestPermission
        : null,
    reminderScheduler: scheduler,
  ),
);

class _TestDriver implements ProgrammeReminderDriver {
  _TestDriver({this.native = true});
  final bool native;
  bool allowed = false;
  bool channel = true;
  int requests = 0;
  final tests = <({int id, String title, String body, String channel})>[];
  final openedSettings = <bool>[];

  @override
  bool get supported => native;

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  Future<bool> requestPermission() async {
    requests++;
    return allowed = true;
  }

  @override
  Future<bool> reminderChannelEnabled() async => channel;

  @override
  Future<bool> openSettings({required bool remindersOnly}) async {
    openedSettings.add(remindersOnly);
    return true;
  }

  @override
  Future<void> showTest({
    required int id,
    required String title,
    required String body,
    required String channel,
  }) async => tests.add((id: id, title: title, body: body, channel: channel));

  @override
  Future<List<PendingProgrammeReminder>> pending() async => [];

  @override
  Future<void> put(PlannedProgrammeReminder reminder) async {}

  @override
  Future<void> cancel(int id) async {}
}
