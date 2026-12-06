import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../features/account/my_kp_screen.dart';
import '../features/backend/conference_api.dart';
import '../features/book/book_screen.dart';
import '../features/contacts/contact_share_screen.dart';
import '../features/contacts/saved_contacts_screen.dart';
import '../features/programme/programme.dart';
import '../features/programme/programme_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/today/today_screen.dart';
import '../features/venue/venue_maps_screen.dart';
import '../features/info/information_screen.dart';
import '../l10n/generated/app_localizations.dart';
import '../l10n/nynorsk.dart';
import 'conference_upgrade_alert.dart';
import 'edition.dart';
import 'startup_splash.dart';
import 'space_artwork.dart';

class ConferenceApp extends StatefulWidget {
  const ConferenceApp({
    super.key,
    required this.store,
    this.edition = ConferenceEdition.kp2027,
    this.backend,
    this.backendLoader,
    this.preferencesStore,
    this.contactsStore,
  }) : assert(backend == null || backendLoader == null);

  final SavedActivitiesStore store;
  final ConferenceEdition edition;
  final ConferenceApi? backend;
  final Future<ConferenceApi?> Function()? backendLoader;
  final AppPreferencesStore? preferencesStore;
  final SavedContactsStore? contactsStore;

  @override
  State<ConferenceApp> createState() => _ConferenceAppState();
}

class _ConferenceAppState extends State<ConferenceApp> {
  late final _storeUpgrader = createStoreUpgrader();
  static const _splashDelay = Duration(milliseconds: 300);
  static const _programmeRefreshInterval = Duration(hours: 1);
  late final AppLifecycleListener _programmeLifecycle;
  Timer? _programmeRefreshTimer;
  late Future<void> _initialization;
  Timer? _splashTimer;
  bool _showStartupSplash = false;
  ConferenceApi? _backend;
  bool _backendReady = false;
  ProgrammeController? _controller;
  final _preferences = ValueNotifier(const AppPreferences());
  Future<void> _pendingPreferenceWrite = Future.value();

  Future<bool> _updatePreferences(AppPreferences value) async {
    _preferences.value = value;
    setState(() {});
    final store = widget.preferencesStore;
    if (store == null) return true;
    final write = _pendingPreferenceWrite.then((_) => store.write(value));
    _pendingPreferenceWrite = write.then<void>((_) {}, onError: (Object _) {});
    try {
      await write;
      return true;
    } catch (_) {
      return false;
    }
  }

  void _openOffline(BuildContext context, ProgrammeController controller) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => OfflineStatusScreen(controller: controller),
      ),
    );
  }

  void _openSettings(BuildContext context, ProgrammeController controller) {
    final navigator = Navigator.of(context);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (context) => ListenableBuilder(
          listenable: controller,
          builder: (_, _) => SettingsScreen(
            preferences: _preferences,
            onChanged: _updatePreferences,
            programmeActivities: controller.schedulePublished == false
                ? const []
                : controller.activities,
            showOfflineGuide: () => navigator.push(
              MaterialPageRoute<void>(
                builder: (context) =>
                    OfflineStatusScreen(controller: controller),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _programmeLifecycle = AppLifecycleListener(
      onStateChange: (_) => _scheduleProgrammeRefresh(),
    );
    _backend = widget.backend;
    _backendReady = widget.backendLoader == null;
    _startInitialization();
  }

  void _startInitialization() {
    _showStartupSplash = false;
    _splashTimer?.cancel();
    _splashTimer = Timer(_splashDelay, () {
      if (mounted) setState(() => _showStartupSplash = true);
    });
    _initialization = _initialize().whenComplete(() => _splashTimer?.cancel());
  }

  Future<void> _initialize() async {
    if (!_backendReady) {
      final loaded = await widget.backendLoader!();
      if (!mounted) {
        loaded?.close();
        return;
      }
      _backend = loaded;
      _backendReady = true;
    }
    final backend = _backend;
    final cached = backend is CachedProgrammeApi
        ? await backend.loadCachedProgramme()
        : null;
    final activities = [
      if (backend != null)
        for (final item in cached?.items ?? const [])
          Activity.fromProgrammeItem(item, backend.programmeSource),
    ];
    final saved = await widget.store.read();
    AppPreferences? savedPreferences;
    try {
      savedPreferences = await widget.preferencesStore?.read();
    } catch (_) {
      // Invalid preferences must not block opening the guide.
    }
    if (!mounted) return;
    if (savedPreferences != null) {
      _preferences.value = savedPreferences;
      setState(() {});
    }
    final controller = ProgrammeController(
      activities,
      widget.store,
      saved,
      cacheTimestamp: backend is CachedProgrammeApi
          ? () => backend.lastProgrammeSavedAt
          : null,
      publicationStatus: backend is ProgrammePublicationApi
          ? () => backend.schedulePublished
          : null,
      refreshProgramme: backend == null
          ? null
          : () async {
              final items = await backend.loadProgramme();
              return [
                for (final item in items)
                  Activity.fromProgrammeItem(item, backend.programmeSource),
              ];
            },
    );
    _controller = controller;
    controller.addListener(_scheduleProgrammeRefresh);
    _scheduleProgrammeRefresh();
  }

  bool get _inForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  // One timer for the entire app; manual and automatic refresh share it.
  // Time from the last attempt avoids retrying every time an offline app
  // is briefly backgrounded or its local favourites change.
  void _scheduleProgrammeRefresh() {
    _programmeRefreshTimer?.cancel();
    _programmeRefreshTimer = null;
    final controller = _controller;
    if (!_inForeground ||
        controller == null ||
        !controller.isLive ||
        controller.loading) {
      return;
    }
    final attempted = controller.lastRefreshAttemptAt;
    final elapsed = attempted == null
        ? _programmeRefreshInterval
        : DateTime.now().toUtc().difference(attempted);
    final remaining = elapsed.isNegative
        ? _programmeRefreshInterval
        : _programmeRefreshInterval - elapsed;
    if (remaining <= Duration.zero) {
      unawaited(controller.refresh());
    } else {
      _programmeRefreshTimer = Timer(remaining, () {
        if (mounted && _inForeground) unawaited(controller.refresh());
      });
    }
  }

  @override
  void dispose() {
    _programmeLifecycle.dispose();
    _programmeRefreshTimer?.cancel();
    _controller?.removeListener(_scheduleProgrammeRefresh);
    _controller?.dispose();
    _preferences.dispose();
    _splashTimer?.cancel();
    _backend?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      theme: widget.edition.theme(
        Brightness.light,
        colourBlind: _preferences.value.colourBlind,
      ),
      darkTheme: widget.edition.theme(
        Brightness.dark,
        colourBlind: _preferences.value.colourBlind,
      ),
      themeMode: _preferences.value.themeMode,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        NynorskControlFallback<MaterialLocalizations>(
          GlobalMaterialLocalizations.delegate,
        ),
        NynorskControlFallback<CupertinoLocalizations>(
          GlobalCupertinoLocalizations.delegate,
        ),
        NynorskControlFallback<WidgetsLocalizations>(
          GlobalWidgetsLocalizations.delegate,
        ),
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      locale: switch (_preferences.value.languageCode) {
        final code? => Locale(code),
        null => null,
      },
      localeListResolutionCallback: resolveDeviceLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      home: FutureBuilder(
        future: _initialization,
        builder: (context, snapshot) {
          final strings = AppLocalizations.of(context)!;
          if (_controller case final controller?) {
            final shell = _ConferenceShell(
              edition: widget.edition,
              controller: controller,
              backend: _backend,
              contactsStore: widget.contactsStore,
              onSettings: (context) => _openSettings(context, controller),
              onOffline: (context) => _openOffline(context, controller),
            );
            final upgrader = _storeUpgrader;
            return upgrader == null
                ? shell
                : ConferenceUpgradeAlert(upgrader: upgrader, child: shell);
          }
          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasError) {
            return Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          strings.savedActivitiesLoadError,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => setState(_startInitialization),
                          child: Text(strings.retry),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          if (!_showStartupSplash) {
            return Scaffold(
              backgroundColor: Theme.of(context).colorScheme.surface,
            );
          }
          return StartupSplash(
            title: strings.appTitle,
            loadingLabel: strings.startupLoading,
          );
        },
      ),
    );
  }
}

enum _Destination { today, programme, myKp, book, info }

class _ConferenceShell extends StatefulWidget {
  const _ConferenceShell({
    required this.edition,
    required this.controller,
    required this.backend,
    required this.onSettings,
    required this.onOffline,
    required this.contactsStore,
  });

  final ConferenceEdition edition;
  final ProgrammeController controller;
  final ConferenceApi? backend;
  final void Function(BuildContext) onSettings;
  final void Function(BuildContext) onOffline;
  final SavedContactsStore? contactsStore;

  @override
  State<_ConferenceShell> createState() => _ConferenceShellState();
}

class _ConferenceShellState extends State<_ConferenceShell> {
  _Destination _destination = _Destination.today;
  bool _savedOnly = false;
  int _filterReset = 0;
  bool _bookOpened = false;

  void _openProgramme({required bool savedOnly}) {
    setState(() {
      _destination = _Destination.programme;
      _savedOnly = savedOnly;
      _filterReset++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final edition = widget.edition;
    final roomyPage =
        _destination == _Destination.today ||
        _destination == _Destination.programme;
    final labels = [
      strings.today,
      strings.programme,
      strings.myKp,
      strings.book,
      strings.info,
    ];
    const icons = [
      Icons.today_outlined,
      Icons.calendar_month_outlined,
      Icons.person_outline_rounded,
      Icons.menu_book_rounded,
      Icons.more_horiz_rounded,
    ];

    const selectedIcons = [
      Icons.today,
      Icons.calendar_month,
      Icons.person_rounded,
      Icons.menu_book_rounded,
      Icons.more_horiz_rounded,
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (theme.brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        body: SpaceBackdrop(
          brand: edition.brand,
          child: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                key: const Key('conference-content-width'),
                constraints: BoxConstraints(maxWidth: roomyPage ? 960 : 720),
                child: IndexedStack(
                  index: _destination.index,
                  children: [
                    TodayScreen(
                      edition: edition,
                      controller: widget.controller,
                      onProgramme: () => _openProgramme(savedOnly: false),
                      onSavedProgramme: () => _openProgramme(savedOnly: true),
                      active: _destination == _Destination.today,
                      onUpdates: () => openEventUpdates(context),
                      onMap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const VenueMapsScreen(),
                        ),
                      ),
                      onOffline: () => widget.onOffline(context),
                    ),
                    ProgrammeScreen(
                      key: ValueKey(_filterReset),
                      active: _destination == _Destination.programme,
                      edition: edition,
                      controller: widget.controller,
                      savedOnly: _savedOnly,
                      onViewChanged: (value) =>
                          setState(() => _savedOnly = value),
                    ),
                    if (widget.backend case final backend?)
                      MyKpScreen(
                        api: backend,
                        edition: edition,
                        programme: widget.controller,
                        active: _destination == _Destination.myKp,
                      )
                    else
                      _GuidePage(
                        title: strings.myKp,
                        children: [
                          _GuideSection(
                            icon: Icons.login,
                            title: strings.signIn,
                            body: strings.accountBackendUnavailable,
                          ),
                        ],
                      ),
                    if (_bookOpened)
                      const BookScreen()
                    else
                      const SizedBox.shrink(),
                    InformationScreen(
                      onShareContact: () => openContactSharing(context),
                      onSavedContacts: switch (widget.contactsStore) {
                        final store? => () => openSavedContacts(context, store),
                        null => null,
                      },
                      onOffline: () => widget.onOffline(context),
                      onSettings: () => widget.onSettings(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: ColoredBox(
          color: theme.colorScheme.surfaceContainer,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Divider(height: 1, thickness: 1),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: NavigationBar(
                    selectedIndex: _destination.index,
                    labelBehavior:
                        MediaQuery.textScalerOf(context).scale(14) > 17
                        ? NavigationDestinationLabelBehavior.onlyShowSelected
                        : NavigationDestinationLabelBehavior.alwaysShow,
                    onDestinationSelected: (index) => setState(() {
                      _destination = _Destination.values[index];
                      if (_destination == _Destination.book) _bookOpened = true;
                    }),
                    destinations: [
                      for (var index = 0; index < labels.length; index++)
                        NavigationDestination(
                          icon: Icon(icons[index]),
                          selectedIcon: Icon(selectedIcons[index]),
                          label: labels[index],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuidePage extends StatelessWidget {
  const _GuidePage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      ...children,
    ],
  );
}

class _GuideSection extends StatelessWidget {
  const _GuideSection({this.icon, this.title, required this.body});

  final IconData? icon;
  final String? title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon case final symbol?) ...[
              Icon(symbol, color: theme.colorScheme.primary),
              const SizedBox(height: 10),
            ],
            if (title case final heading?) ...[
              Text(heading, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
            ],
            Text(body, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
