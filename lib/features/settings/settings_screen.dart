import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../app/guide_header_style.dart';
import '../notifications/push_notifications.dart';
import '../programme/programme_screen.dart' show ProgrammeLayout;
import '../reminders/programme_reminder_scheduler.dart';

const appLanguages = <String, String>{
  'en': 'English',
  'da': 'Dansk',
  'nb': 'Norsk bokmål',
  'nn': 'Norsk nynorsk',
  'sv': 'Svenska',
  'fi': 'Suomi',
};

const _languageFlags = {
  'en': 'gb',
  'da': 'dk',
  'nb': 'no',
  'nn': 'no',
  'sv': 'se',
  'fi': 'fi',
};

/// Use only the primary device language, falling back to English.
Locale resolveDeviceLocale(
  List<Locale>? preferred,
  Iterable<Locale> supported,
) {
  final primary = preferred?.firstOrNull?.languageCode;
  final code = primary == 'no' ? 'nb' : primary;
  return supported.where((locale) => locale.languageCode == code).firstOrNull ??
      const Locale('en');
}

const _defaultReminderLeadMinutes = 15;
const _reminderLeadChoices = [5, 10, 15, 20, 25, 30, 45, 60, 90, 120];

const appTextSizeSteps = [100, 115, 130, 150, 175, 200];

/// The app preference cannot shrink a larger system accessibility setting.
class AppTextScaler extends TextScaler {
  const AppTextScaler(this.system, this.percent);
  final TextScaler system;
  final int percent;

  @override
  double scale(double fontSize) {
    final native = system.scale(fontSize);
    final chosen = fontSize * percent / 100;
    return native > chosen ? native : chosen;
  }

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is AppTextScaler &&
      other.system == system &&
      other.percent == percent;

  @override
  int get hashCode => Object.hash(system, percent);
}

class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.system,
    this.colourBlind = false,
    this.showBadgeText = true,
    this.hideTimetableTip = false,
    this.languageCode,
    this.appTextPercent,
    this.allowMobileDownloads = false,
    this.reminderLeadMinutes = _defaultReminderLeadMinutes,
    this.programmeLayout = ProgrammeLayout.list,
    this.dismissedTodayNewsIds = const {},
  });

  factory AppPreferences.fromJson(Map<String, dynamic> data) => AppPreferences(
    themeMode:
        ThemeMode.values
            .where((mode) => mode.name == data['themeMode'])
            .firstOrNull ??
        ThemeMode.system,
    programmeLayout:
        ProgrammeLayout.values
            .where((layout) => layout.name == data['programmeLayout'])
            .firstOrNull ??
        ProgrammeLayout.list,
    dismissedTodayNewsIds: switch (data['dismissedTodayNewsIds']) {
      final List<Object?> items => Set.unmodifiable(items.whereType<String>()),
      _ => const {},
    },
    colourBlind: data['colourBlind'] == true,
    showBadgeText: data['showBadgeText'] != false,
    hideTimetableTip: data['hideTimetableTip'] == true,
    allowMobileDownloads: data['allowMobileDownloads'] == true,
    reminderLeadMinutes: !data.containsKey('reminderLeadMinutes')
        ? _defaultReminderLeadMinutes
        : _reminderLeadChoices.contains(data['reminderLeadMinutes'])
        ? data['reminderLeadMinutes'] as int
        : null,
    appTextPercent: appTextSizeSteps.contains(data['appTextPercent'])
        ? data['appTextPercent'] as int
        : null,
    languageCode: appLanguages.containsKey(data['languageCode'])
        ? data['languageCode'] as String
        : null,
  );

  final ThemeMode themeMode;
  final bool colourBlind;
  final bool showBadgeText;
  final bool hideTimetableTip;
  final bool allowMobileDownloads;
  final int? reminderLeadMinutes;
  final ProgrammeLayout programmeLayout;
  final Set<String> dismissedTodayNewsIds;
  // Null follows the phone; English is a valid explicit choice.
  final String? languageCode;
  final int? appTextPercent;

  AppPreferences copyWith({
    ThemeMode? themeMode,
    bool? colourBlind,
    bool? showBadgeText,
    bool? hideTimetableTip,
    bool? allowMobileDownloads,
    ProgrammeLayout? programmeLayout,
    Set<String>? dismissedTodayNewsIds,
  }) => AppPreferences(
    themeMode: themeMode ?? this.themeMode,
    colourBlind: colourBlind ?? this.colourBlind,
    showBadgeText: showBadgeText ?? this.showBadgeText,
    hideTimetableTip: hideTimetableTip ?? this.hideTimetableTip,
    languageCode: languageCode,
    appTextPercent: appTextPercent,
    allowMobileDownloads: allowMobileDownloads ?? this.allowMobileDownloads,
    reminderLeadMinutes: reminderLeadMinutes,
    programmeLayout: programmeLayout ?? this.programmeLayout,
    dismissedTodayNewsIds: dismissedTodayNewsIds == null
        ? this.dismissedTodayNewsIds
        : Set.unmodifiable(dismissedTodayNewsIds),
  );

  AppPreferences withReminderLead(int? minutes) => AppPreferences(
    themeMode: themeMode,
    programmeLayout: programmeLayout,
    dismissedTodayNewsIds: dismissedTodayNewsIds,
    colourBlind: colourBlind,
    showBadgeText: showBadgeText,
    hideTimetableTip: hideTimetableTip,
    languageCode: languageCode,
    appTextPercent: appTextPercent,
    allowMobileDownloads: allowMobileDownloads,
    reminderLeadMinutes: _reminderLeadChoices.contains(minutes)
        ? minutes
        : null,
  );

  AppPreferences withLanguage(String? code) => AppPreferences(
    themeMode: themeMode,
    programmeLayout: programmeLayout,
    dismissedTodayNewsIds: dismissedTodayNewsIds,
    colourBlind: colourBlind,
    showBadgeText: showBadgeText,
    hideTimetableTip: hideTimetableTip,
    languageCode: appLanguages.containsKey(code) ? code : null,
    appTextPercent: appTextPercent,
    allowMobileDownloads: allowMobileDownloads,
    reminderLeadMinutes: reminderLeadMinutes,
  );

  AppPreferences withAppTextPercent(int? percent) => AppPreferences(
    themeMode: themeMode,
    programmeLayout: programmeLayout,
    dismissedTodayNewsIds: dismissedTodayNewsIds,
    colourBlind: colourBlind,
    showBadgeText: showBadgeText,
    hideTimetableTip: hideTimetableTip,
    languageCode: languageCode,
    appTextPercent: appTextSizeSteps.contains(percent) ? percent : null,
    allowMobileDownloads: allowMobileDownloads,
    reminderLeadMinutes: reminderLeadMinutes,
  );

  Map<String, dynamic> toJson() => {
    'themeMode': themeMode.name,
    if (programmeLayout != ProgrammeLayout.list)
      'programmeLayout': programmeLayout.name,
    if (dismissedTodayNewsIds.isNotEmpty)
      'dismissedTodayNewsIds': dismissedTodayNewsIds.toList(),
    'colourBlind': colourBlind,
    'showBadgeText': showBadgeText,
    if (hideTimetableTip) 'hideTimetableTip': true,
    if (languageCode != null) 'languageCode': languageCode,
    if (appTextPercent != null) 'appTextPercent': appTextPercent,
    if (allowMobileDownloads) 'allowMobileDownloads': true,
    'reminderLeadMinutes': reminderLeadMinutes ?? 0,
  };
}

abstract interface class AppPreferencesStore {
  Future<AppPreferences> read();
  Future<void> write(AppPreferences preferences);
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.preferences,
    required this.onChanged,
    required this.showDownloads,
    this.requestReminderPermission,
    this.reminderScheduler,
  });

  final ValueNotifier<AppPreferences> preferences;
  final Future<bool> Function(AppPreferences) onChanged;
  final VoidCallback showDownloads;
  final Future<bool> Function()? requestReminderPermission;
  final ProgrammeReminderScheduler? reminderScheduler;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  ProgrammeReminderPermission? _permission;
  bool _busy = false;
  int _checkRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Event Updates can grant OS permission while this route is still in the
    // stack. Refresh after its shared push preference changes as well as resume.
    PushNotificationsScope.of(context);
    unawaited(_check());
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reminderScheduler != oldWidget.reminderScheduler) {
      _permission = null;
      unawaited(_check());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _change(BuildContext context, AppPreferences next) async {
    if (await widget.onChanged(next) || !context.mounted) return;
    final strings = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.settingsSaveFailed)));
  }

  Future<void> _selectLead(BuildContext context, int? choice) async {
    final strings = AppLocalizations.of(context)!;
    if (!context.mounted || choice == null) return;
    if (choice > 0) {
      final permission = widget.requestReminderPermission;
      if (permission == null || !await permission()) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(strings.programmeReminderPermission)),
          );
        }
        return;
      }
    }
    if (context.mounted) {
      await _change(context, widget.preferences.value.withReminderLead(choice));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final updates = PushNotificationsScope.of(context);
    return Scaffold(
      body: Column(
        children: [
          GuidePageHeader(title: strings.settings),
          Expanded(
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ValueListenableBuilder(
                    valueListenable: widget.preferences,
                    builder: (context, current, child) {
                      final activeLanguage =
                          current.languageCode ??
                          resolveDeviceLocale([
                            Localizations.localeOf(context),
                          ], AppLocalizations.supportedLocales).languageCode;
                      final isDark = theme.brightness == Brightness.dark;
                      final accent = current.colourBlind
                          ? (isDark
                                ? const Color(0xff88ccee)
                                : const Color(0xff004488))
                          : scheme.primary;
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                        children: [
                          _SettingsPanel(
                            key: const Key('settings-preferences-panel'),
                            heading: strings.settingsPreferences,
                            icon: Icons.tune_rounded,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      strings.themePreference,
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 8),
                                    _themeOptions(
                                      context,
                                      strings,
                                      current,
                                      accent,
                                    ),
                                  ],
                                ),
                              ),
                              const Divider(height: 1),
                              _SettingsToggle(
                                key: const Key('show-badge-text'),
                                value: current.showBadgeText,
                                title: strings.badgeTextMode,
                                description: strings.badgeTextExplanation,
                                onChanged: (value) => _change(
                                  context,
                                  widget.preferences.value.copyWith(
                                    showBadgeText: value,
                                  ),
                                ),
                              ),
                              const Divider(height: 1),
                              _SettingsToggle(
                                key: const Key('allow-mobile-downloads'),
                                value: current.allowMobileDownloads,
                                title: strings.allowMobileDownloads,
                                description: strings.allowMobileDownloadsHint,
                                onChanged: (value) => _change(
                                  context,
                                  widget.preferences.value.copyWith(
                                    allowMobileDownloads: value,
                                  ),
                                ),
                              ),
                              const Divider(height: 1),
                              _SettingsToggle(
                                key: const Key('public-event-notifications'),
                                title: strings.guidePushEnable,
                                description: strings.guidePushDescription,
                                value: updates?.enabled ?? false,
                                onChanged: updates == null || updates.changing
                                    ? null
                                    : updates.setEnabled,
                              ),
                              if (updates?.changing == true)
                                const LinearProgressIndicator(),
                              if (updates?.error case final error?)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    8,
                                  ),
                                  child: Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      switch (error) {
                                        PushUpdateError.permissionDenied =>
                                          strings.guidePushPermissionDenied,
                                        PushUpdateError.changeFailed =>
                                          strings.guidePushChangeFailed,
                                      },
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: scheme.error),
                                    ),
                                  ),
                                )
                              else if (updates == null)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    8,
                                  ),
                                  child: Text(
                                    strings.guideEventUpdatesPending,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              const Divider(height: 1),
                              _SettingsControlRow(
                                title: strings.languagePreference,
                                description: strings.programmeEnglishNotice,
                                dropdown: true,
                                control: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: scheme.outlineVariant,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Semantics(
                                    label: strings.languagePreference,
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        key: const Key('app-language-dropdown'),
                                        value: activeLanguage,
                                        isExpanded: true,
                                        itemHeight: null,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        selectedItemBuilder: (context) => [
                                          for (final language
                                              in appLanguages.entries)
                                            _LanguageOption(
                                              label: language.value,
                                              flag:
                                                  _languageFlags[language.key]!,
                                            ),
                                        ],
                                        items: [
                                          for (final language
                                              in appLanguages.entries)
                                            DropdownMenuItem(
                                              value: language.key,
                                              child: _LanguageOption(
                                                label: language.value,
                                                flag:
                                                    _languageFlags[language
                                                        .key]!,
                                                selected:
                                                    activeLanguage ==
                                                    language.key,
                                              ),
                                            ),
                                        ],
                                        onChanged: (value) {
                                          if (value != null &&
                                              current.languageCode != value) {
                                            _change(
                                              context,
                                              current.withLanguage(value),
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (widget.reminderScheduler != null ||
                                  widget.requestReminderPermission != null) ...[
                                const Divider(height: 1),
                                _reminderLead(context, current),
                              ],
                            ],
                          ),
                          const SizedBox(height: 24),
                          _SettingsPanel(
                            key: const Key('settings-accessibility-panel'),
                            heading: strings.settingsAccessibility,
                            icon: Icons.accessibility_new_rounded,
                            children: [
                              _SettingsToggle(
                                key: const Key('colour-blind-palette'),
                                activeThumbColor: scheme.surfaceContainerLowest,
                                activeTrackColor: accent,
                                value: current.colourBlind,
                                title: strings.colourBlindMode,
                                description: strings.colourBlindExplanation,
                                onChanged: (value) => _change(
                                  context,
                                  widget.preferences.value.copyWith(
                                    colourBlind: value,
                                  ),
                                ),
                              ),
                              const Divider(height: 1),
                              _AppTextSizeSetting(
                                percent: current.appTextPercent,
                                onChanged: (percent) => _change(
                                  context,
                                  widget.preferences.value.withAppTextPercent(
                                    percent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          _SettingsPanel(
                            children: [
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                title: Text(strings.settingsOfflineDownloads),
                                subtitle: Text(strings.offlineDownloadsManage),
                                trailing: Icon(
                                  Icons.chevron_right,
                                  color: accent,
                                ),
                                onTap: widget.showDownloads,
                              ),
                            ],
                          ),
                          if (widget.reminderScheduler != null) ...[
                            const SizedBox(height: 24),
                            _SettingsPanel(
                              key: const Key(
                                'settings-notification-testing-panel',
                              ),
                              heading: strings.settingsNotificationTesting,
                              icon: Icons.notifications_outlined,
                              children: [_notificationTesting(context)],
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _themeOptions(
    BuildContext context,
    AppLocalizations strings,
    AppPreferences current,
    Color accent,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stack =
                constraints.maxWidth < 245 ||
                MediaQuery.textScalerOf(context).scale(14) > 17;
            final choices = [
              for (final (mode, label, icon) in [
                (
                  ThemeMode.system,
                  strings.themeSystem,
                  Icons.brightness_auto_outlined,
                ),
                (
                  ThemeMode.light,
                  strings.themeLight,
                  Icons.light_mode_outlined,
                ),
                (ThemeMode.dark, strings.themeDark, Icons.dark_mode_outlined),
              ])
                ChoiceChip(
                  showCheckmark: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 8,
                  ),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  avatar: Icon(
                    current.themeMode == mode ? Icons.check_rounded : icon,
                    size: 16,
                    color: current.themeMode == mode
                        ? accent
                        : scheme.onSurfaceVariant,
                  ),
                  label: Text(label),
                  labelStyle: TextStyle(
                    color: current.themeMode == mode
                        ? accent
                        : scheme.onSurfaceVariant,
                  ),
                  backgroundColor: scheme.surfaceContainerHigh,
                  selectedColor: scheme.surfaceContainerLowest,
                  side: BorderSide(
                    color: current.themeMode == mode
                        ? accent
                        : Colors.transparent,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  selected: current.themeMode == mode,
                  onSelected: (selected) {
                    if (selected) {
                      _change(context, current.copyWith(themeMode: mode));
                    }
                  },
                ),
            ];
            return Semantics(
              container: true,
              label: strings.themePreference,
              child: stack
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: choices,
                    )
                  : Row(
                      children: [
                        for (final choice in choices) Expanded(child: choice),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _check() async {
    final revision = ++_checkRevision;
    final scheduler = widget.reminderScheduler;
    if (scheduler == null) return;
    final state = await scheduler.notificationPermission();
    if (mounted && revision == _checkRevision) {
      setState(() => _permission = state);
    }
  }

  Future<void> _attempt(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _report(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _enable() => _attempt(() async {
    final requestPermission = widget.requestReminderPermission;
    if (requestPermission == null) return;
    await requestPermission();
    if (mounted) await _check();
  });

  Future<void> _openSystem() => _attempt(() async {
    final opened = await widget.reminderScheduler?.openNotificationSettings(
      remindersOnly: _permission == ProgrammeReminderPermission.channelDisabled,
    );
    if (!mounted || opened == true) return;
    _report(AppLocalizations.of(context)!.settingsNotificationOpenFailed);
  });

  Future<void> _test() => _attempt(() async {
    final strings = AppLocalizations.of(context)!;
    final scheduler = widget.reminderScheduler;
    if (scheduler == null) return;
    if (_permission == ProgrammeReminderPermission.unsupported) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(strings.settingsNotificationTestTitle),
          content: Text(
            '${strings.settingsNotificationTestBody}\n\n${strings.settingsNotificationPreviewOnly}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        ),
      );
      return;
    }

    final result = await scheduler.showTestReminder(
      title: strings.settingsNotificationTestTitle,
      body: strings.settingsNotificationTestBody,
      channel: strings.programmeReminders,
    );
    if (!mounted) return;
    _report(switch (result) {
      ProgrammeTestReminderResult.sent => strings.settingsNotificationTestSent,
      ProgrammeTestReminderResult.failed =>
        strings.settingsNotificationTestFailed,
      ProgrammeTestReminderResult.permissionRequired =>
        strings.programmeReminderPermission,
    });
    await _check();
  });

  String _leadLabel(AppLocalizations strings, int minutes) {
    if (minutes == 0) return strings.programmeReminderOff;
    if (minutes < 60) return strings.programmeReminderMinutes(minutes);
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    return remainder == 0
        ? strings.programmeReminderHours(hours)
        : strings.programmeReminderHourAndMinutes(hours, remainder);
  }

  Widget _reminderLead(BuildContext context, AppPreferences current) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return _SettingsControlRow(
      title: strings.programmeReminders,
      description: strings.programmeReminderLead,
      dropdown: true,
      control: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: theme.colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Semantics(
          label: strings.programmeReminderLead,
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              key: const Key('programme-reminder-lead'),
              value: current.reminderLeadMinutes ?? 0,
              isExpanded: true,
              itemHeight: null,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              items: [
                for (final minutes in [0, ..._reminderLeadChoices])
                  DropdownMenuItem(
                    value: minutes,
                    child: Text(_leadLabel(strings, minutes)),
                  ),
              ],
              onChanged: _busy || widget.requestReminderPermission == null
                  ? null
                  : (value) => _attempt(() async {
                      await _selectLead(context, value);
                      if (mounted) await _check();
                    }),
            ),
          ),
        ),
      ),
    );
  }

  Widget _notificationTesting(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final status = switch (_permission) {
      ProgrammeReminderPermission.enabled =>
        strings.settingsNotificationAllowed,
      ProgrammeReminderPermission.disabled =>
        strings.settingsNotificationDisabled,
      ProgrammeReminderPermission.channelDisabled =>
        strings.settingsNotificationChannelDisabled,
      ProgrammeReminderPermission.unsupported =>
        strings.settingsNotificationPreviewOnly,
      ProgrammeReminderPermission.unavailable =>
        strings.settingsNotificationUnavailable,
      null => strings.settingsNotificationChecking,
    };
    final canTest =
        _permission == ProgrammeReminderPermission.enabled ||
        _permission == ProgrammeReminderPermission.unsupported;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              status,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (_permission == ProgrammeReminderPermission.disabled &&
              widget.requestReminderPermission != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _busy ? null : _enable,
                child: Text(strings.settingsNotificationEnable),
              ),
            ),
          if (_permission == ProgrammeReminderPermission.unavailable)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _busy ? null : () => _attempt(_check),
                child: Text(strings.settingsNotificationRefresh),
              ),
            ),
          if (widget.reminderScheduler!.supported)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _busy ? null : _openSystem,
                child: Text(strings.settingsNotificationOpenSystem),
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const Key('test-programme-reminder'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _busy || !canTest ? null : _test,
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text(strings.settingsNotificationTest),
          ),
        ],
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({
    required this.label,
    required this.flag,
    this.selected = false,
  });

  final String label;
  final String flag;
  final bool selected;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 24,
        height: 18,
        child: Image.asset(
          'assets/flags/$flag.png',
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(child: Text(label)),
      if (selected) ...[
        const SizedBox(width: 6),
        ExcludeSemantics(
          child: Icon(
            Icons.check,
            size: 16,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ],
    ],
  );
}

class _AppTextSizeSetting extends StatefulWidget {
  const _AppTextSizeSetting({required this.percent, required this.onChanged});

  final int? percent;
  final ValueChanged<int?> onChanged;

  @override
  State<_AppTextSizeSetting> createState() => _AppTextSizeSettingState();
}

class _AppTextSizeSettingState extends State<_AppTextSizeSetting>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeTextScaleFactor() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final percent = widget.percent;
    final onChanged = widget.onChanged;
    final index = appTextSizeSteps.indexOf(percent ?? 100);
    final sampleSize = theme.textTheme.titleMedium?.fontSize ?? 16;
    final effectivePercent =
        (100 * MediaQuery.textScalerOf(context).scale(sampleSize) / sampleSize)
            .round();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(strings.settingsAppTextSize, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            strings.settingsAppTextSizeHint,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton(
                key: const Key('app-text-size-decrease'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: index > 0
                    ? () => onChanged(
                        index == 1 ? null : appTextSizeSteps[index - 1],
                      )
                    : null,
                child: Semantics(
                  label: strings.settingsDecreaseAppText,
                  excludeSemantics: true,
                  child: const Text('A−'),
                ),
              ),
              if (percent case final current?)
                Semantics(
                  liveRegion: true,
                  child: Text(strings.settingsAppTextPercent(current)),
                ),
              OutlinedButton(
                key: const Key('app-text-size-increase'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: index < appTextSizeSteps.length - 1
                    ? () => onChanged(appTextSizeSteps[index + 1])
                    : null,
                child: Semantics(
                  label: strings.settingsIncreaseAppText,
                  excludeSemantics: true,
                  child: const Text('A+'),
                ),
              ),
              TextButton(
                key: const Key('app-text-size-reset'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: percent == null ? null : () => onChanged(null),
                child: Text(strings.settingsSystemTextSize),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.settingsTextSizePreview(
                      strings.settingsAppTextPercent(effectivePercent),
                    ),
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    strings.settingsTextSizeSample,
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsControlRow extends StatelessWidget {
  const _SettingsControlRow({
    required this.title,
    required this.description,
    required this.control,
    this.dropdown = false,
  });

  final String title;
  final String description;
  final Widget control;
  final bool dropdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Text(title, style: theme.textTheme.titleMedium);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaled = MediaQuery.textScalerOf(context).scale(14);
          final stack =
              dropdown && (constraints.maxWidth < 252 || scaled >= 23);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stack) ...[
                heading,
                const SizedBox(height: 6),
                control,
              ] else
                Row(
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: 8),
                    if (dropdown)
                      SizedBox(
                        width: (constraints.maxWidth * .56)
                            .clamp(132, 220)
                            .toDouble(),
                        child: control,
                      )
                    else
                      control,
                  ],
                ),
              const SizedBox(height: 2),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SettingsToggle extends StatelessWidget {
  const _SettingsToggle({
    super.key,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
    this.activeThumbColor,
    this.activeTrackColor,
  });

  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeThumbColor;
  final Color? activeTrackColor;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return MergeSemantics(
      child: InkWell(
        onTap: change == null ? null : () => change(!value),
        excludeFromSemantics: true,
        canRequestFocus: false,
        child: _SettingsControlRow(
          title: title,
          description: description,
          control: Switch(
            value: value,
            onChanged: change,
            activeThumbColor: activeThumbColor,
            activeTrackColor: activeTrackColor,
            padding: EdgeInsets.zero,
            materialTapTargetSize: MaterialTapTargetSize.padded,
          ),
        ),
      ),
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({
    super.key,
    required this.children,
    this.heading,
    this.icon,
  });

  final List<Widget> children;
  final String? heading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: theme.brightness == Brightness.dark
          ? colors.surfaceContainerLow
          : colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (heading case final label?)
            Material(
              color: Color.alphaBlend(
                colors.primary.withValues(
                  alpha: theme.brightness == Brightness.dark ? .16 : .10,
                ),
                colors.surfaceContainerLow,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    if (icon case final glyph?) ...[
                      ExcludeSemantics(
                        child: Icon(glyph, color: colors.onSurface, size: 20),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Semantics(
                        container: true,
                        header: true,
                        child: Text(label, style: theme.textTheme.titleMedium),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ...children,
        ],
      ),
    );
  }
}
