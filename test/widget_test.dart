import 'package:flutter/services.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/app/conference_page_header.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/conference_api.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/features/programme/programme_screen.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';

void main() {
  test(
    'programme view persists in JSON through unrelated preference changes',
    () {
      expect(AppPreferences.fromJson({}).programmeLayout, ProgrammeLayout.list);
      expect(
        AppPreferences.fromJson({'programmeLayout': 'renamed'}).programmeLayout,
        ProgrammeLayout.list,
      );
      final selected = const AppPreferences()
          .copyWith(programmeLayout: ProgrammeLayout.rooms)
          .withLanguage('da')
          .withReminderLead(45)
          .withAppTextPercent(130)
          .copyWith(allowMobileDownloads: true);
      expect(
        AppPreferences.fromJson(selected.toJson()).programmeLayout,
        ProgrammeLayout.rooms,
      );
    },
  );

  testWidgets(
    'unpublished program retains the remembered timetable until times return',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final prefs = _ProgrammeLayoutPreferences();
      final backend = _LayoutProgrammeBackend();
      final menu = find.byKey(const Key('programme-view-menu'));
      final grid = find.byKey(const Key('programme-timetable-grid'));

      Future<void> start() async {
        await tester.pumpWidget(
          ConferenceApp(
            store: _MemoryStore(),
            preferencesStore: prefs,
            backend: backend,
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> select(ProgrammeLayout layout) async {
        await tap(menu);
        await tap(find.byKey(ValueKey('programme-view-${layout.name}')));
      }

      Finder menuIcon(IconData icon) =>
          find.descendant(of: menu, matching: find.byIcon(icon));
      await start();
      await tap(find.widgetWithText(NavigationDestination, 'Program'));
      expect(menuIcon(Icons.view_agenda_outlined), findsOneWidget);
      expect(prefs.writes, 0);
      await select(ProgrammeLayout.timetable);
      expect(grid, findsWidgets);
      final writes = prefs.writes;
      await tap(find.byKey(const Key('programme-tab-saved')));
      expect(grid, findsNothing);
      expect(menu, findsNothing);
      await tap(find.byKey(const Key('programme-tab-full')));
      expect(grid, findsWidgets);
      expect(prefs.writes, writes);

      backend.schedulePublished = false;
      await tap(find.byTooltip('Refresh program'));
      expect(menu, findsNothing);
      expect(grid, findsNothing);
      expect(prefs.writes, writes);
      await tester.pumpWidget(const SizedBox());
      await start();
      await tap(find.widgetWithText(NavigationDestination, 'Program'));
      expect(grid, findsNothing);
      backend.schedulePublished = true;
      await tap(find.byTooltip('Refresh program'));
      expect(grid, findsWidgets);
      expect(prefs.writes, writes);

      await select(ProgrammeLayout.list);
      expect(menuIcon(Icons.view_agenda_outlined), findsOneWidget);
      expect((await prefs.read()).programmeLayout, ProgrammeLayout.list);
      expect(prefs.writes, writes + 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('main tab titles share a compact top-aligned header', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _start(tester, _MemoryStore());

    Finder inHeader(String label) => find.descendant(
      of: find.byType(ConferencePageHeader),
      matching: find.text(label),
    );
    final todayTitle = tester.getTopLeft(inHeader('Knudepunkt 27'));
    final todayHeader = tester.getRect(find.byType(ConferencePageHeader));
    expect(todayHeader.height, 64);
    expect(todayTitle.dy - todayHeader.top, 8);
    expect(inHeader('Vejen · 4–7 March'), findsNothing);

    Future<void> checkTab(String tab, String title) async {
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(inHeader(title)), todayTitle);
      expect(
        tester.getSize(find.byType(ConferencePageHeader)).height,
        todayHeader.height,
      );
    }

    await checkTab('Program', 'Program');
    expect(tester.getTopLeft(inHeader('Last updated')).dy, todayTitle.dy);
    await checkTab('My KP', 'My KP');
    expect(find.text('MyKP Login'), findsOneWidget);
    await checkTab('Book', 'Conference Book');
    expect(inHeader('Digital edition'), findsNothing);
    expect(inHeader('EPUB preview'), findsNothing);
    await checkTab('More', 'More');
    expect(tester.takeException(), isNull);
  });

  test('app text size keeps system scaling and survives other preferences', () {
    final prefs = const AppPreferences()
        .withAppTextPercent(130)
        .withLanguage('da')
        .withReminderLead(45)
        .copyWith(themeMode: ThemeMode.dark);
    expect(AppPreferences.fromJson(prefs.toJson()).appTextPercent, 130);
    expect(
      AppPreferences.fromJson({'appTextPercent': '130'}).appTextPercent,
      isNull,
    );
    expect(
      prefs.withAppTextPercent(null).toJson().containsKey('appTextPercent'),
      isFalse,
    );
    expect(const AppTextScaler(TextScaler.noScaling, 130).scale(20), 26);
    expect(const AppTextScaler(TextScaler.linear(2), 130).scale(20), 40);
  });

  testWidgets('Settings text size changes app navigation and persists', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = _MemoryPreferences();
    Future<void> start() async {
      await tester.pumpWidget(
        ConferenceApp(
          store: _MemoryStore(),
          preferencesStore: prefs,
          backend: _ProgrammeBackend(),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openSettings() async {
      await tester.tap(find.byType(NavigationDestination).last);
      await tester.pumpAndSettle();
      final settings = find.byKey(const Key('info-settings'));
      await tester.ensureVisible(settings);
      await tester.pumpAndSettle();
      await tester.tap(settings);
      await tester.pumpAndSettle();
    }

    Future<void> scrollTo(Finder finder) async {
      final list = find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(finder, 230, scrollable: list);
      await tester.pumpAndSettle();
    }

    await start();
    await openSettings();
    final increase = find.byKey(const Key('app-text-size-increase'));
    await scrollTo(increase);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    expect(find.text('Preview · approx. 100%'), findsOneWidget);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<Text>(find.textContaining('Preview · approx.'))
          .map((widget) => widget.data),
      ['Preview · approx. 160%'],
    );
    expect(prefs.value.appTextPercent, isNull);
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    await tester.pumpAndSettle();
    expect(find.text('Preview · approx. 100%'), findsOneWidget);
    await scrollTo(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(prefs.value.appTextPercent, 115);
    await scrollTo(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(prefs.value.appTextPercent, 130);
    expect(MediaQuery.textScalerOf(tester.element(increase)).scale(20), 26);
    expect(find.text('Preview · approx. 130%'), findsOneWidget);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    await tester.pumpAndSettle();
    await scrollTo(increase);
    expect(MediaQuery.textScalerOf(tester.element(increase)).scale(20), 32);
    expect(
      tester
          .widgetList<Text>(find.textContaining('Preview · approx.'))
          .map((widget) => widget.data),
      ['Preview · approx. 160%'],
    );
    expect(prefs.value.appTextPercent, 130);
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      MediaQuery.textScalerOf(tester.element(find.byType(NavigationBar)))
          .scale(20),
      26,
    );
    await tester.pumpWidget(const SizedBox());
    await start();
    expect(
      MediaQuery.textScalerOf(tester.element(find.byType(NavigationBar)))
          .scale(20),
      26,
    );
    await openSettings();
    final reset = find.byKey(const Key('app-text-size-reset'));
    await scrollTo(reset);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(prefs.value.appTextPercent, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('calendar export includes only the locally saved schedule', (
    tester,
  ) async {
    final store = _MemoryStore();
    await store.write({'https://example.test#1'});
    await _start(tester, store);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    final export = find.byKey(const Key('export-my-schedule'));
    expect(export, findsNothing);
    await tester.tap(find.text('My Schedule (1)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(export);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export My Schedule'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 1 selected'), findsOneWidget);
    expect(find.text('Designing hopeful worlds'), findsOneWidget);
    expect(find.text('Making space for newcomers'), findsNothing);
    await tester.tap(find.byKey(const Key('calendar-review-clear-all')));
    await tester.pumpAndSettle();
    expect(find.text('0 of 1 selected'), findsOneWidget);
    await tester.tap(find.byKey(const Key('calendar-review-cancel')));
    await tester.pumpAndSettle();
    expect(await store.read(), {'https://example.test#1'});
    expect(find.text('My Schedule (1)'), findsOneWidget);
  });
  testWidgets('the app follows the device locale without a manual choice', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = [const Locale('da', 'DK')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await _start(tester, _MemoryStore());

    expect(find.text('Tak, fordi du bruger appen!'), findsOneWidget);
    final nav = find.byType(NavigationBar);
    expect(Localizations.localeOf(tester.element(nav)), const Locale('da'));

    tester.platformDispatcher.localesTestValue = [
      const Locale('it', 'IT'),
      const Locale('da', 'DK'),
    ];
    await tester.pumpAndSettle();
    expect(find.text('Thanks for using the app!'), findsOneWidget);
    expect(Localizations.localeOf(tester.element(nav)), const Locale('en'));
  });

  testWidgets('Nynorsk is selectable and survives an app restart', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1250));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.localesTestValue = [const Locale('it', 'IT')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final prefs = _MemoryPreferences();
    Future<void> start() async {
      await tester.pumpWidget(
        ConferenceApp(
          store: _MemoryStore(),
          preferencesStore: prefs,
          backend: _ProgrammeBackend(),
        ),
      );
      await tester.pumpAndSettle();
    }

    await start();
    await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
    await tester.pumpAndSettle();
    final settings = find.byKey(const Key('info-settings'));
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    final picker = find.byKey(const Key('app-language-dropdown'));
    final dropdown = tester.widget<DropdownButton<String>>(picker);
    expect(dropdown.value, 'en');
    expect(prefs.value.languageCode, isNull);
    expect(dropdown.items!.map((choice) => choice.value), [
      'en',
      'da',
      'nb',
      'nn',
      'sv',
      'fi',
    ]);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(find.text('Phone language'), findsNothing);
    final flags = tester.widgetList<Image>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName.startsWith('assets/flags/'),
      ),
    );
    expect(
      flags.map((image) => (image.image as AssetImage).assetName).toSet(),
      {
        'gb',
        'dk',
        'no',
        'se',
        'fi',
      }.map((code) => 'assets/flags/$code.png').toSet(),
    );
    // Tapping the current fallback must still set an explicit override.
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(prefs.value.languageCode, 'en');
    tester.platformDispatcher.localesTestValue = [const Locale('da', 'DK')];
    await tester.pumpAndSettle();
    expect(Localizations.localeOf(tester.element(picker)), const Locale('en'));
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Norsk nynorsk').last);
    await tester.pumpAndSettle();
    expect(prefs.value.languageCode, 'nn');
    expect(
      Localizations.localeOf(tester.element(find.text('Norsk nynorsk'))),
      const Locale('nn'),
    );
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.localesTestValue = [const Locale('sv', 'SE')];
    await tester.pumpAndSettle();
    expect(
      Localizations.localeOf(tester.element(find.text('Norsk nynorsk'))),
      const Locale('nn'),
    );
    await tester.pumpWidget(const SizedBox());
    await start();
    expect(
      Localizations.localeOf(tester.element(find.byType(NavigationBar))),
      const Locale('nn'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('programme refreshes hourly only while foregrounded', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final backend = _CountingProgrammeBackend();
    await tester.pumpWidget(
      ConferenceApp(store: _MemoryStore(), backend: backend),
    );
    await tester.pumpAndSettle();
    expect(backend.fetches, 1);
    await tester.pump(const Duration(minutes: 59));
    expect(backend.fetches, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(backend.fetches, 2);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(hours: 2));
    expect(backend.fetches, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('programme header reports only the last successful fetch', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final backend = _CountingProgrammeBackend()..fail = true;
    await tester.pumpWidget(
      ConferenceApp(store: _MemoryStore(), backend: backend),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    final stamp = find.byKey(const Key('programme-last-fetch'));
    final updated = find.text('Last updated');
    expect(updated, findsOneWidget);
    expect(
      tester.getTopLeft(stamp).dy,
      greaterThan(tester.getTopLeft(updated).dy),
    );
    expect(tester.widget<Text>(stamp).data, 'Not updated yet');
    final refresh = find.byTooltip('Refresh program');
    backend.fail = false;
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    final saved = tester.widget<Text>(stamp).data;
    expect(saved, matches(RegExp(r'\d+:\d{2}')));
    expect(saved, isNot(contains('Last updated')));
    backend.fail = true;
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(stamp).data, saved);
  });

  testWidgets('browse the programme from the API and search by room', (
    tester,
  ) async {
    await _start(tester, _MemoryStore());
    expect(find.text('Thanks for using the app!'), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    expect(find.text('Designing hopeful worlds'), findsOneWidget);
    expect(find.byKey(const Key('programme-view-menu')), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    final appContext = tester.element(find.byType(NavigationBar));
    expect(
      NavigationBarTheme.of(appContext).indicatorColor,
      isNot(Colors.transparent),
    );
    expect(find.byIcon(Icons.calendar_month), findsOneWidget);

    await tester.tap(find.text('Designing hopeful worlds'));
    await tester.pumpAndSettle();
    expect(find.textContaining('10:00–11:00'), findsOneWidget);
    expect(find.text('Room A'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Room B');
    await tester.pumpAndSettle();
    expect(find.text('Making space for newcomers'), findsOneWidget);
    expect(find.text('Designing hopeful worlds'), findsNothing);
  });

  testWidgets(
    'an unconnected build shows no demo activities and explains sign-in',
    (tester) async {
      await tester.pumpWidget(ConferenceApp(store: _MemoryStore()));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
      await tester.pumpAndSettle();
      expect(find.textContaining('connected to the program'), findsOneWidget);
      expect(find.text('Designing hopeful worlds'), findsNothing);

      await tester.tap(find.widgetWithText(NavigationDestination, 'My KP'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Sign-in requires a connected build'),
        findsOneWidget,
      );
      expect(find.byType(TextFormField), findsNothing);
    },
  );

  testWidgets('program search matches descriptions without bypassing filters', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _start(tester, _MemoryStore());
    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    final search = find.byType(TextField);
    final first = find.text('Designing hopeful worlds');
    final second = find.text('Making space for newcomers');
    Future<void> query(String text) async {
      await tester.enterText(search, text);
      await tester.pumpAndSettle();
    }

    await query('LANTERN siGnal');
    expect(first, findsOneWidget);
    expect(second, findsNothing);
    await query('hopeful');
    expect(first, findsOneWidget); // Title and description match only once.
    await query('newcomers');
    expect(second, findsOneWidget); // No description; title still works.
    await query('Workshop');
    expect(second, findsOneWidget); // Existing format match.
    await query('Design');
    expect(first, findsOneWidget);
    expect(second, findsOneWidget); // Existing area match.
    await query('not present');
    expect(first, findsNothing);
    expect(second, findsNothing);

    await query('lantern signal');
    expect(first, findsOneWidget);
    await tester.tap(find.byKey(const Key('programme-filter-button')));
    await tester.pumpAndSettle();
    final picker = find.byKey(const Key('programme-rooms-picker'));
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Room B'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(first, findsNothing);
    expect(second, findsNothing);
  });

  testWidgets('saved activities survive a fresh launch and flag a clash', (
    tester,
  ) async {
    final store = _MemoryStore();
    await _start(tester, store);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('save-https://example.test#1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-https://example.test#2')));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await _start(tester, store);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Schedule (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Designing hopeful worlds'), findsOneWidget);
    expect(find.text('Making space for newcomers'), findsOneWidget);
    expect(find.text('Overlaps another saved activity'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('save-https://example.test#2')));
    await tester.pumpAndSettle();
    expect(find.text('Making space for newcomers'), findsNothing);
    expect(find.text('Overlaps another saved activity'), findsNothing);
  });

  testWidgets(
    'a chosen program layout survives restart and switching program tabs',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final prefs = _MemoryPreferences();
      Future<void> start() async {
        await tester.pumpWidget(
          ConferenceApp(
            store: _MemoryStore(),
            backend: _ProgrammeBackend(),
            preferencesStore: prefs,
          ),
        );
        await tester.pumpAndSettle();
      }

      final view = find.byKey(const Key('programme-view-menu'));
      Future<void> browse() async {
        await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
        await tester.pumpAndSettle();
      }

      Future<void> select(String label) async {
        await tester.tap(view);
        await tester.pumpAndSettle();
        await tester.tap(
          find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
          ),
        );
        await tester.pumpAndSettle();
      }

      await start();
      await browse();
      expect(prefs.value.programmeLayout, ProgrammeLayout.list);
      await select('By room');
      expect(prefs.value.programmeLayout, ProgrammeLayout.rooms);
      await tester.pumpWidget(const SizedBox());
      // Simulate the persisted representation rather than retaining a live object.
      prefs.value = AppPreferences.fromJson(prefs.value.toJson());
      await start();
      await browse();
      await tester.tap(find.text('My Schedule (0)'));
      await tester.pumpAndSettle();
      expect(view, findsNothing);
      expect(prefs.value.programmeLayout, ProgrammeLayout.rooms);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Today'));
      await tester.pumpAndSettle();
      await browse();
      await tester.tap(find.text('Full program'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: view,
          matching: find.byIcon(Icons.meeting_room_outlined),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('programme can switch to rooms and recover from no results', (
    tester,
  ) async {
    await _start(tester, _MemoryStore());
    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('By room'),
        matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
      ),
    );
    await tester.pumpAndSettle();
    final listScroll = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Room A').first,
      150,
      scrollable: listScroll,
    );
    expect(find.text('Room A'), findsWidgets);
    await tester.drag(find.byType(ListView), const Offset(0, 1000));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, 'xyz no matching activities');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear all filters'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await tester.tap(find.byKey(const Key('programme-view-menu')));
    await tester.pumpAndSettle();
    final selectedRoom = find.byKey(const Key('programme-view-rooms'));
    final activeTile = find.descendant(
      of: selectedRoom,
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.selected == true,
      ),
    );
    expect(activeTile, findsOneWidget);
  });

  testWidgets(
    'room timetable shows a date and room values without layout errors',
    (tester) async {
      await _start(tester, _MemoryStore());
      await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('programme-view-menu')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.ancestor(
          of: find.text('Timetable'),
          matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
        ),
      );
      await tester.pumpAndSettle();
      final listScroll = find
          .descendant(
            of: find.byKey(const PageStorageKey('programme-timetable')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Room A'),
        140,
        scrollable: listScroll,
      );
      expect(find.textContaining('Room timetable'), findsOneWidget);
      expect(find.text('Room A'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('landscape timetable alone hides the phone navigation bar', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.display.size = const Size(390, 844);
    tester.view.display.devicePixelRatio = 1;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.display.resetSize);
    addTearDown(tester.view.display.resetDevicePixelRatio);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _launch(tester, _MemoryStore());
    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    final menu = find.byKey(const Key('programme-view-menu'));
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-timetable')));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const Key('programme-timetable-grid')), findsWidgets);

    tester.view.physicalSize = const Size(844, 390);
    await tester.binding.setSurfaceSize(const Size(844, 390));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    final timetable = find.byKey(const PageStorageKey('programme-timetable'));
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: timetable, matching: find.byType(Scrollable)).first,
    );
    scroll.position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(
      menu.hitTestable(),
      findsOneWidget,
      reason:
          'offset=${scroll.position.pixels} menu=${tester.getRect(menu)} '
          'headings=${tester.widgetList(find.byKey(const Key('programme-timetable-room-headings'))).length} '
          'date=${tester.getRect(find.textContaining('Room timetable').first)}',
    );
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-view-list')));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('filter sheet applies selected categories on confirmation', (
    tester,
  ) async {
    await _start(tester, _MemoryStore());
    await tester.tap(find.widgetWithText(NavigationDestination, 'Program'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('programme-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('programme-format:Workshop')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filter (1)'), findsOneWidget);
    expect(find.byKey(const Key('programme-filter-panel')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Today and More open the same organiser updates screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _start(tester, _MemoryStore());
    await tester.tap(find.byTooltip('Event updates'));
    await tester.pumpAndSettle();
    expect(
      find.text('This app can’t receive organizer updates yet.'),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
    await tester.pumpAndSettle();
    expect(find.text('Event updates'), findsNothing);
    await tester.tap(find.byKey(const Key('more-event-updates')));
    await tester.pumpAndSettle();
    expect(
      find.text('This app can’t receive organizer updates yet.'),
      findsOneWidget,
    );
  });

  testWidgets('theme and colour-blind settings survive an app restart', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = _MemoryPreferences();
    Future<void> start() async {
      await tester.pumpWidget(
        ConferenceApp(
          store: _MemoryStore(),
          preferencesStore: prefs,
          backend: _ProgrammeBackend(),
        ),
      );
      await tester.pumpAndSettle();
    }

    await start();
    await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
    await tester.pumpAndSettle();
    final settings = find.byKey(const Key('info-settings'));
    await tester.scrollUntilVisible(
      settings,
      220,
      scrollable: find.descendant(
        of: find.byKey(const PageStorageKey('info')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(settings.hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Dark'));
    await tester.pumpAndSettle();
    final colorBlind = find.text('Color-blind mode');
    await tester.dragUntilVisible(
      colorBlind.hitTestable(),
      find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
      const Offset(0, -180),
    );
    await tester.tap(colorBlind.hitTestable());
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
      Brightness.dark,
    );
    expect(prefs.value.colourBlind, isTrue);
    await tester.pumpWidget(const SizedBox());
    await start();
    expect(
      Theme.of(tester.element(find.text('Thanks for using the app!')))
          .brightness,
      Brightness.dark,
    );
  });

  testWidgets(
    'More opens Contacts with camera scanning instead of pasted text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final contacts = _MemoryContacts();
      await tester.pumpWidget(
        ConferenceApp(
          store: _MemoryStore(),
          contactsStore: contacts,
          backend: _ProgrammeBackend(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'My KP'));
      await tester.pumpAndSettle();
      expect(find.text('Contacts').hitTestable(), findsNothing);
      expect(find.text('Share my contact').hitTestable(), findsNothing);
      await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
      await tester.pumpAndSettle();
      final savedContacts = find.text('Contacts');
      await tester.ensureVisible(savedContacts);
      await tester.tap(savedContacts.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Scan QR code'), findsOneWidget);
      expect(find.text('Import a contact card'), findsNothing);
      expect(contacts.entries, isEmpty);
    },
  );

  testWidgets('main navigation fits a narrow device at large text size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 690));
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _launch(tester, _MemoryStore());

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    expect(find.text('More').hitTestable(), findsWidgets);
    final credit = find.text('Developed by Not A Hero');
    final guideScroll = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    final about = find.byKey(const Key('info-about'));
    await tester.scrollUntilVisible(about, 140, scrollable: guideScroll);
    await tester.pumpAndSettle();
    await tester.tap(about);
    await tester.pumpAndSettle();
    expect(credit, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320dp main headers are compact and MyKP links fit', (
    tester,
  ) async {
    // Match the shipped fonts on the narrow Android screen.
    await tester.runAsync(() async {
      final display = FontLoader(StitchType.displayFamily)
        ..addFont(rootBundle.load('assets/fonts/Exo2.ttf'));
      final body = FontLoader(StitchType.textFamily)
        ..addFont(rootBundle.load('assets/fonts/Montserrat.ttf'));
      await display.load();
      await body.load();
    });
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _launch(tester, _MemoryStore());

    final header = find.byType(ConferencePageHeader);
    for (final tab in ['Today', 'Program', 'My KP', 'Book', 'More']) {
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pumpAndSettle();
      expect(tester.getSize(header).height, lessThan(64), reason: tab);
      if (tab == 'My KP') {
        final link = find.byKey(const Key('my-kp-browser-website'));
        final nav = find.byType(NavigationBar);
        expect(link.hitTestable(), findsOneWidget);
        final scroll = find.ancestor(
          of: link,
          matching: find.byType(Scrollable),
        );
        expect(
          tester.state<ScrollableState>(scroll).position.maxScrollExtent,
          0,
        );
        expect(
          tester.getBottomLeft(link).dy,
          lessThan(tester.getTopLeft(nav).dy),
        );
        final title = tester.getRect(
          find.descendant(of: header, matching: find.text('My KP')),
        );
        final bar = tester.getRect(header);
        expect(title.top - bar.top, closeTo(bar.bottom - title.bottom, 0.1));
      }
    }
    expect(tester.takeException(), isNull);
  });
}

Future<void> _start(WidgetTester tester, SavedActivitiesStore store) async {
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await _launch(tester, store);
}

Future<void> _launch(WidgetTester tester, SavedActivitiesStore store) async {
  await tester.pumpWidget(
    ConferenceApp(store: store, backend: _ProgrammeBackend()),
  );
  await tester.pumpAndSettle();
}

class _ProgrammeBackend implements ConferenceApi {
  @override
  String get programmeSource => 'https://example.test';

  ProgrammeItem _item(int id, String title, String format, String room) =>
      ProgrammeItem.fromJson({
        'id': id,
        'name': title,
        'description': id == 1 ? 'Hopeful worlds use a lantern signal.' : '',
        'area': {'name': 'Design'},
        'format': {'name': format},
        'sessions': [
          {
            'start': '2027-03-04T10:00:00+01:00',
            'stop': '2027-03-04T11:00:00+01:00',
            'location': room,
          },
        ],
      });

  @override
  Future<List<ProgrammeItem>> loadProgramme() async => [
    _item(1, 'Designing hopeful worlds', 'Presentation', 'Room A'),
    _item(2, 'Making space for newcomers', 'Workshop', 'Room B'),
  ];

  @override
  Future<MyKp?> loadAccount() async => null;
  @override
  Future<MyKp> signIn(String email, String password) =>
      throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  void close() {}
}

class _LayoutProgrammeBackend extends _ProgrammeBackend
    implements ProgrammePublicationApi {
  @override
  bool schedulePublished = true;
}

class _ProgrammeLayoutPreferences implements AppPreferencesStore {
  Map<String, dynamic> _saved = {};
  int writes = 0;

  @override
  Future<AppPreferences> read() async => AppPreferences.fromJson(_saved);

  @override
  Future<void> write(AppPreferences preferences) async {
    writes++;
    _saved = preferences.toJson();
  }
}

class _CountingProgrammeBackend extends _ProgrammeBackend {
  int fetches = 0;
  bool fail = false;

  @override
  Future<List<ProgrammeItem>> loadProgramme() async {
    fetches++;
    if (fail) throw StateError('test connection failed');
    return super.loadProgramme();
  }
}

class _MemoryContacts implements SavedContactsStore {
  List<SavedContact> entries = [];

  @override
  Future<List<SavedContact>> read() async => List.of(entries);

  @override
  Future<void> write(List<SavedContact> contacts) async =>
      entries = List.of(contacts);
}

class _MemoryPreferences implements AppPreferencesStore {
  AppPreferences value = const AppPreferences();

  @override
  Future<AppPreferences> read() async => value;

  @override
  Future<void> write(AppPreferences preferences) async => value = preferences;
}

class _MemoryStore implements SavedActivitiesStore {
  Set<String> _saved = {};

  @override
  Future<Set<String>> read() async => Set.of(_saved);

  @override
  Future<void> write(Set<String> ids) async => _saved = Set.of(ids);
}
