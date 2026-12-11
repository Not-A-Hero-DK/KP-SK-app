import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../features/account/my_kp_screen.dart';
import '../features/backend/api_models.dart';
import '../features/backend/conference_api.dart';
import '../features/book/book_screen.dart';
import '../features/book/book_updates.dart';
import '../features/book/offline_downloads_screen.dart';
import '../features/contacts/contact_draft.dart';
import '../features/contacts/contact_share_screen.dart';
import '../features/contacts/saved_contacts_screen.dart';
import '../features/programme/programme.dart';
import '../features/programme/programme_screen.dart';
import '../features/notifications/push_notifications.dart';
import '../features/reminders/programme_reminder_scope.dart';
import '../features/settings/settings_screen.dart';
import '../features/today/today_screen.dart';
import '../features/today/today_announcements.dart';
import '../features/info/information_screen.dart';
import '../l10n/conference_localizations.dart';
import '../l10n/generated/app_localizations.dart';
import 'conference_page_header.dart';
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
    this.contactDrafts,
    this.todayAnnouncements,
  }) : assert(backend == null || backendLoader == null);

  final SavedActivitiesStore store;
  final ConferenceEdition edition;
  final ConferenceApi? backend;
  final Future<ConferenceApi?> Function()? backendLoader;
  final AppPreferencesStore? preferencesStore;
  final SavedContactsStore? contactsStore;
  final ContactDraftRepository? contactDrafts;
  final ValueListenable<List<TodayAnnouncement>>? todayAnnouncements;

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
  late final _bookUpdates = BookScreen.configuredUpdates();
  int _bookDownloadGeneration = 0;
  ProgrammeController? _controller;
  late final _reminders = ProgrammeReminderScheduler(edition: widget.edition);
  List<ProgrammeItem>? _registeredActivities;
  int _reminderAccountRequest = 0;
  int _reminderPermissionRevision = 0;

  Future<bool> _requestReminderPermission() async {
    final allowed = await _reminders.requestPermission();
    if (allowed && mounted) {
      setState(() => _reminderPermissionRevision++);
    }
    return allowed;
  }

  void _updateReminderActivities(List<ProgrammeItem> items) {
    _reminderAccountRequest++;
    if (mounted) {
      setState(() => _registeredActivities = List.unmodifiable(items));
    }
  }

  Future<void> _refreshReminderAccount() async {
    final backend = _backend;
    if (!_reminders.supported ||
        backend == null ||
        _preferences.value.reminderLeadMinutes == null) {
      return;
    }
    final request = ++_reminderAccountRequest;
    try {
      final account = await backend.loadAccount();
      if (mounted && request == _reminderAccountRequest) {
        _updateReminderActivities(account?.scheduledActivities ?? const []);
      }
    } catch (_) {
      // A network failure does not invalidate previously queued reminders.
    }
  }

  final _preferences = ValueNotifier(const AppPreferences());
  Future<void> _pendingPreferenceWrite = Future.value();

  Future<bool> _updatePreferences(AppPreferences value) async {
    final previous = _preferences.value;
    _preferences.value = value;
    setState(() {});
    if (value.reminderLeadMinutes == null) {
      _reminderAccountRequest++;
    } else if (previous.reminderLeadMinutes == null) {
      unawaited(_refreshReminderAccount());
    }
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

  void _openSettings(BuildContext context) {
    final navigator = Navigator.of(context);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (context) => SettingsScreen(
          preferences: _preferences,
          onChanged: _updatePreferences,
          reminderScheduler: _reminders,
          requestReminderPermission: _reminders.supported
              ? _requestReminderPermission
              : null,
          showDownloads: () => navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => OfflineDownloadsScreen(
                programme: _controller,
                edition: widget.edition,
                updates: _bookUpdates,
                onRemoved: () {
                  if (mounted) setState(() => _bookDownloadGeneration++);
                },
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
              unawaited(_refreshReminderAccount());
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
      builder: (context, child) {
        final root = PushNotificationsViewport(child: child!);
        final percent = _preferences.value.appTextPercent;
        if (percent == null) return root;
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: AppTextScaler(media.textScaler, percent),
          ),
          child: root,
        );
      },
      theme: widget.edition.theme(
        Brightness.light,
        colourBlind: _preferences.value.colourBlind,
        showBadgeText: _preferences.value.showBadgeText,
      ),
      darkTheme: widget.edition.theme(
        Brightness.dark,
        colourBlind: _preferences.value.colourBlind,
        showBadgeText: _preferences.value.showBadgeText,
      ),
      themeMode: _preferences.value.themeMode,
      localizationsDelegates: conferenceLocalizationsDelegates,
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
            final shell = ProgrammeReminderScope(
              scheduler: _reminders,
              controller: controller,
              leadMinutes: _preferences.value.reminderLeadMinutes,
              permissionRevision: _reminderPermissionRevision,
              registered: _registeredActivities,
              child: _ConferenceShell(
                edition: widget.edition,
                controller: controller,
                backend: _backend,
                contactsStore: widget.contactsStore,
                contactDrafts: widget.contactDrafts,
                onSettings: _openSettings,
                todayAnnouncements: widget.todayAnnouncements,
                dismissedTodayNewsIds: _preferences.value.dismissedTodayNewsIds,
                onDismissTodayNews: (id) => unawaited(
                  _updatePreferences(
                    _preferences.value.copyWith(
                      dismissedTodayNewsIds: {
                        ..._preferences.value.dismissedTodayNewsIds,
                        id,
                      },
                    ),
                  ),
                ),
                bookUpdates: _bookUpdates,
                allowMobileDownloads: _preferences.value.allowMobileDownloads,
                bookDownloadGeneration: _bookDownloadGeneration,
                onScheduledActivitiesChanged: _updateReminderActivities,
                hideTimetableTip: _preferences.value.hideTimetableTip,
                programmeLayout: _preferences.value.programmeLayout,
                onProgrammeLayoutChanged: (layout) => unawaited(
                  _updatePreferences(
                    _preferences.value.copyWith(programmeLayout: layout),
                  ),
                ),
                onHideTimetableTip: () => unawaited(
                  _updatePreferences(
                    _preferences.value.copyWith(hideTimetableTip: true),
                  ),
                ),
              ),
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
    required this.todayAnnouncements,
    required this.dismissedTodayNewsIds,
    required this.onDismissTodayNews,
    required this.bookUpdates,
    required this.allowMobileDownloads,
    required this.bookDownloadGeneration,
    required this.onScheduledActivitiesChanged,
    required this.hideTimetableTip,
    required this.onHideTimetableTip,
    required this.programmeLayout,
    required this.onProgrammeLayoutChanged,
    required this.contactsStore,
    required this.contactDrafts,
  });

  final ConferenceEdition edition;
  final ProgrammeController controller;
  final ConferenceApi? backend;
  final void Function(BuildContext) onSettings;
  final ValueListenable<List<TodayAnnouncement>>? todayAnnouncements;
  final Set<String> dismissedTodayNewsIds;
  final ValueChanged<String> onDismissTodayNews;
  final BookUpdates? bookUpdates;
  final bool allowMobileDownloads;
  final int bookDownloadGeneration;
  final ValueChanged<List<ProgrammeItem>> onScheduledActivitiesChanged;
  final bool hideTimetableTip;
  final VoidCallback onHideTimetableTip;
  final ProgrammeLayout programmeLayout;
  final ValueChanged<ProgrammeLayout> onProgrammeLayoutChanged;
  final SavedContactsStore? contactsStore;
  final ContactDraftRepository? contactDrafts;

  @override
  State<_ConferenceShell> createState() => _ConferenceShellState();
}

class _ConferenceShellState extends State<_ConferenceShell> {
  _Destination _destination = _Destination.today;
  bool _savedOnly = false;
  bool _showsTimetable = false;
  bool _bookOpened = false;

  Widget _today(BuildContext context, List<TodayAnnouncement> announcements) =>
      TodayScreen(
        edition: widget.edition,
        controller: widget.controller,
        announcements: announcements,
        dismissedNewsIds: widget.dismissedTodayNewsIds,
        onDismissNews: widget.onDismissTodayNews,
        active: _destination == _Destination.today,
        onUpdates: () => openEventUpdates(context),
        onAboutApp: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const AboutConferenceScreen()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final edition = widget.edition;
    final hideTimetableNavigation =
        _destination == _Destination.programme &&
        !_savedOnly &&
        _showsTimetable &&
        widget.controller.schedulePublished != false &&
        widget.controller.activities.any((item) => item.sessions.isNotEmpty) &&
        isNarrowNativePhone(context) &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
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
                    if (widget.todayAnnouncements case final announcements?)
                      ValueListenableBuilder(
                        valueListenable: announcements,
                        builder: (context, items, _) => _today(context, items),
                      )
                    else
                      _today(context, const []),
                    ProgrammeScreen(
                      active: _destination == _Destination.programme,
                      hideTimetableTip: widget.hideTimetableTip,
                      onHideTimetableTip: widget.onHideTimetableTip,
                      preferredLayout: widget.programmeLayout,
                      onLayoutChanged: widget.onProgrammeLayoutChanged,
                      onTimetableChanged: (value) {
                        if (_showsTimetable != value) {
                          setState(() => _showsTimetable = value);
                        }
                      },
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
                        onScheduledActivitiesChanged:
                            widget.onScheduledActivitiesChanged,
                      )
                    else
                      ListView(
                        children: [
                          ConferencePageHeader(
                            title: strings.signIn,
                            brand: edition.brand,
                          ),
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: _GuideSection(
                              icon: Icons.login,
                              body: strings.accountBackendUnavailable,
                            ),
                          ),
                        ],
                      ),
                    if (_bookOpened)
                      BookScreen(
                        key: ValueKey(widget.bookDownloadGeneration),
                        active: _destination == _Destination.book,
                        updates: widget.bookUpdates,
                        allowMobileDownloads: widget.allowMobileDownloads,
                      )
                    else
                      const SizedBox.shrink(),
                    InformationScreen(
                      onShareContact: () => openContactSharing(
                        context,
                        drafts: widget.contactDrafts,
                      ),
                      onSavedContacts: switch (widget.contactsStore) {
                        final store? => () => openSavedContacts(
                          context,
                          store,
                          drafts: widget.contactDrafts,
                        ),
                        null => null,
                      },
                      onSettings: () => widget.onSettings(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: hideTimetableNavigation
            ? null
            : ColoredBox(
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
                              ? NavigationDestinationLabelBehavior
                                    .onlyShowSelected
                              : NavigationDestinationLabelBehavior.alwaysShow,
                          onDestinationSelected: (index) => setState(() {
                            _destination = _Destination.values[index];
                            if (_destination == _Destination.book) {
                              _bookOpened = true;
                            }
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

class _GuideSection extends StatelessWidget {
  const _GuideSection({this.icon, required this.body});

  final IconData? icon;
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
            Text(body, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
