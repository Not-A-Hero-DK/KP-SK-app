import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../calendar/calendar_export.dart';
import '../info/information_screen.dart';
import '../programme/programme.dart';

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

class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.system,
    this.colourBlind = false,
    this.languageCode,
  });

  factory AppPreferences.fromJson(Map<String, dynamic> data) => AppPreferences(
    themeMode:
        ThemeMode.values
            .where((mode) => mode.name == data['themeMode'])
            .firstOrNull ??
        ThemeMode.system,
    colourBlind: data['colourBlind'] == true,
    languageCode: appLanguages.containsKey(data['languageCode'])
        ? data['languageCode'] as String
        : null,
  );

  final ThemeMode themeMode;
  final bool colourBlind;
  // Null follows the phone; English is a valid explicit choice.
  final String? languageCode;

  AppPreferences copyWith({ThemeMode? themeMode, bool? colourBlind}) =>
      AppPreferences(
        themeMode: themeMode ?? this.themeMode,
        colourBlind: colourBlind ?? this.colourBlind,
        languageCode: languageCode,
      );

  AppPreferences withLanguage(String? code) => AppPreferences(
    themeMode: themeMode,
    colourBlind: colourBlind,
    languageCode: appLanguages.containsKey(code) ? code : null,
  );

  Map<String, dynamic> toJson() => {
    'themeMode': themeMode.name,
    'colourBlind': colourBlind,
    if (languageCode != null) 'languageCode': languageCode,
  };
}

abstract interface class AppPreferencesStore {
  Future<AppPreferences> read();
  Future<void> write(AppPreferences preferences);
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.preferences,
    required this.onChanged,
    required this.showOfflineGuide,
    this.programmeActivities = const [],
  });

  final ValueNotifier<AppPreferences> preferences;
  final Future<bool> Function(AppPreferences) onChanged;
  final VoidCallback showOfflineGuide;
  final List<Activity> programmeActivities;

  Future<void> _change(BuildContext context, AppPreferences next) async {
    if (await onChanged(next) || !context.mounted) return;
    final strings = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.settingsSaveFailed)));
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(strings.settings, style: theme.textTheme.titleMedium),
        backgroundColor: scheme.surfaceContainerLow,
        shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ValueListenableBuilder(
              valueListenable: preferences,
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
                    _sectionHeading(context, strings.appearanceAccessibility),
                    const SizedBox(height: 8),
                    _SettingsPanel(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                strings.themePreference,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              _themeOptions(context, strings, current, accent),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        SwitchListTile(
                          activeThumbColor: scheme.surfaceContainerLowest,
                          activeTrackColor: accent,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          value: current.colourBlind,
                          title: Text(
                            strings.colourBlindMode,
                            style: theme.textTheme.titleMedium,
                          ),
                          subtitle: Text(strings.colourBlindExplanation),
                          onChanged: (value) => _change(
                            context,
                            current.copyWith(colourBlind: value),
                          ),
                        ),
                        if (current.colourBlind)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: _previewBadge(context, strings.knudepunkt),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _sectionHeading(context, strings.languagePreference),
                    const SizedBox(height: 8),
                    _SettingsPanel(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DecoratedBox(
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
                                      items: [
                                        for (final language
                                            in appLanguages.entries)
                                          DropdownMenuItem(
                                            value: language.key,
                                            child: _LanguageOption(
                                              label: language.value,
                                              flag:
                                                  _languageFlags[language.key]!,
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
                              const SizedBox(height: 8),
                              Text(
                                strings.programmeEnglishNotice,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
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
                          subtitle: Text(strings.offlineGuideTitle),
                          trailing: Icon(Icons.chevron_right, color: accent),
                          onTap: showOfflineGuide,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _sectionHeading(context, strings.settingsCalendarExport),
                    const SizedBox(height: 8),
                    _SettingsPanel(
                      children: [
                        CalendarProgrammeTile(activities: programmeActivities),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _SettingsPanel(
                      subtle: true,
                      children: [
                        ListTile(
                          title: Text(strings.guideAbout),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => const AboutConferenceScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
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
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({
    required this.label,
    required this.selected,
    required this.flag,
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

Widget _sectionHeading(BuildContext context, String label) {
  final theme = Theme.of(context);
  return Semantics(
    header: true,
    child: Text(
      label,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        letterSpacing: 1.1,
      ),
    ),
  );
}

Widget _previewBadge(BuildContext context, String label) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final foreground = dark ? const Color(0xffd0e7f6) : const Color(0xff00264d);
  return DecoratedBox(
    decoration: BoxDecoration(
      color: dark ? const Color(0xff00466c) : const Color(0xffe0eeff),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.rocket_launch_outlined, size: 14, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(color: foreground),
          ),
        ],
      ),
    ),
  );
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.children, this.subtle = false});

  final List<Widget> children;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: subtle || theme.brightness == Brightness.dark
          ? colors.surfaceContainerLow
          : colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
