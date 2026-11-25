import 'package:material_ui/material_ui.dart';

class ConferenceEdition {
  const ConferenceEdition({
    required this.year,
    required this.knudepunktAccent,
    required this.aWeekAccent,
    required this.eventTimeOffset,
  });

  static const kp2027 = ConferenceEdition(
    year: 2027,
    knudepunktAccent: Color(0xffac3429),
    aWeekAccent: Color(0xff14675d),
    // Both KP27 events take place before Denmark's daylight-saving change.
    // A live feed should provide a timezone ID for edition-wide conversion.
    eventTimeOffset: Duration(hours: 1),
  );

  final int year;
  final Color knudepunktAccent;
  final Color aWeekAccent;
  final Duration eventTimeOffset;

  DateTime eventTime(DateTime instant) => instant.toUtc().add(eventTimeOffset);

  DateTime eventDay(DateTime instant) {
    final time = eventTime(instant);
    return DateTime.utc(time.year, time.month, time.day);
  }

  ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: knudepunktAccent,
      brightness: brightness,
      surface: dark ? const Color(0xff1c1b1a) : const Color(0xfff8f5ef),
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        height: 70,
      ),
      textTheme: base.textTheme.copyWith(
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.8,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
    );
  }
}
