import 'package:material_ui/material_ui.dart';

abstract final class StitchType {
  static const displayFamily = 'Crimson Pro';
  static const textFamily = 'Lato';
  static const monoFamily = 'Source Code Pro';

  static TextStyle mono(TextStyle? base) =>
      (base ?? const TextStyle()).copyWith(
        fontFamily: monoFamily,
        fontSize: 13,
        height: 18 / 13,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
      );
}

class ConferenceAppearance extends ThemeExtension<ConferenceAppearance> {
  const ConferenceAppearance({required this.colourBlind});

  final bool colourBlind;

  @override
  ConferenceAppearance copyWith({bool? colourBlind}) =>
      ConferenceAppearance(colourBlind: colourBlind ?? this.colourBlind);

  @override
  ConferenceAppearance lerp(ConferenceAppearance? other, double t) =>
      other == null || t < .5 ? this : other;
}

class ConferenceEdition {
  const ConferenceEdition({
    required this.year,
    required this.knudepunktAccent,
    required this.eventTimeOffset,
    this.eventStartsOn,
    this.eventEndsBefore,
  });

  static const kp2027 = ConferenceEdition(
    year: 2027,
    knudepunktAccent: Color(0xff820012),
    // KP27 takes place before Denmark's daylight-saving change.
    // A live feed should provide a timezone ID for edition-wide conversion.
    eventTimeOffset: Duration(hours: 1),
    eventStartsOn: (month: 3, day: 4),
    eventEndsBefore: (month: 3, day: 8),
  );

  final int year;
  final Color knudepunktAccent;
  final Duration eventTimeOffset;
  final ({int month, int day})? eventStartsOn;
  final ({int month, int day})? eventEndsBefore;

  bool isDuringConference(DateTime instant) {
    final start = eventStartsOn;
    final end = eventEndsBefore;
    if (start == null || end == null) return false;
    final local = eventDay(instant);
    return !local.isBefore(DateTime.utc(year, start.month, start.day)) &&
        local.isBefore(DateTime.utc(year, end.month, end.day));
  }

  DateTime eventTime(DateTime instant) => instant.toUtc().add(eventTimeOffset);

  DateTime eventDay(DateTime instant) {
    final time = eventTime(instant);
    return DateTime.utc(time.year, time.month, time.day);
  }

  TextTheme _textTheme(TextTheme base) {
    TextStyle? style(
      TextStyle? source,
      double size,
      double line,
      FontWeight weight, {
      String family = StitchType.textFamily,
      double spacing = 0,
    }) => source?.copyWith(
      fontFamily: family,
      fontSize: size,
      height: line / size,
      fontWeight: weight,
      letterSpacing: spacing,
    );
    const regular = FontWeight.w400;
    const bold = FontWeight.w700;
    const display = FontWeight.w600;
    return base.copyWith(
      displayLarge: style(
        base.displayLarge,
        36,
        42,
        display,
        family: StitchType.displayFamily,
        spacing: -.5,
      ),
      displaySmall: style(
        base.displaySmall,
        28,
        34,
        display,
        family: StitchType.displayFamily,
        spacing: -.25,
      ),
      headlineLarge: style(base.headlineLarge, 24, 30, bold, spacing: -.2),
      headlineMedium: style(base.headlineMedium, 24, 30, bold, spacing: -.2),
      headlineSmall: style(base.headlineSmall, 20, 26, bold),
      titleLarge: style(base.titleLarge, 18, 24, bold),
      titleMedium: style(base.titleMedium, 16, 22, bold, spacing: .1),
      titleSmall: style(base.titleSmall, 14, 20, bold, spacing: .1),
      bodyLarge: style(base.bodyLarge, 16, 24, regular, spacing: .1),
      bodyMedium: style(base.bodyMedium, 14, 20, regular, spacing: .15),
      bodySmall: style(base.bodySmall, 12, 16, regular),
      labelLarge: style(base.labelLarge, 14, 20, bold, spacing: .1),
      labelMedium: style(base.labelMedium, 12, 16, bold, spacing: .25),
      labelSmall: style(base.labelSmall, 11, 14, bold, spacing: .4),
    );
  }

  ThemeData theme(Brightness brightness, {bool colourBlind = false}) {
    final dark = brightness == Brightness.dark;
    Color token(int light, int night) => Color(dark ? night : light);
    final standard =
        ColorScheme.fromSeed(
          seedColor: knudepunktAccent,
          brightness: brightness,
        ).copyWith(
          primary: dark ? const Color(0xffffb3ae) : knudepunktAccent,
          onPrimary: token(0xffffffff, 0xff68000c),
          primaryContainer: token(0xffffedeb, 0xff410005),
          onPrimaryContainer: token(0xff410005, 0xffffdad7),
          secondary: dark ? const Color(0xff8dd3d2) : const Color(0xff1b6969),
          onSecondary: token(0xffffffff, 0xff003737),
          secondaryContainer: token(0xffa8efee, 0xff005a5a),
          onSecondaryContainer: token(0xff003737, 0xffa8efee),
          surface: token(0xfffff8f5, 0xff18120d),
          surfaceDim: token(0xffe4d8cf, 0xff18120d),
          surfaceBright: token(0xfffff8f5, 0xff3f3832),
          surfaceContainerLowest: token(0xffffffff, 0xff120d08),
          surfaceContainerLow: token(0xfffef1e8, 0xff201a15),
          surfaceContainer: token(0xfff9ebe2, 0xff251e19),
          surfaceContainerHigh: token(0xfff3e6dd, 0xff2f2923),
          surfaceContainerHighest: token(0xffede0d7, 0xff3b332d),
          onSurface: token(0xff201a15, 0xffede0d7),
          onSurfaceVariant: token(0xff5a413f, 0xffd0c4bc),
          outline: token(0xff8e706e, 0xffa98987),
          outlineVariant: token(0xffe2bebc, 0xff5a413f),
          error: token(0xffba1a1a, 0xffffb4ab),
          onError: token(0xffffffff, 0xff690004),
          errorContainer: token(0xffffdad5, 0xff930009),
          onErrorContainer: token(0xff930009, 0xffffdad5),
        );
    final scheme = colourBlind
        ? standard.copyWith(
            primary: token(0xff004488, 0xff88ccee),
            onPrimary: token(0xffffffff, 0xff002a45),
            primaryContainer: token(0xffe0eeff, 0xff0a3656),
            onPrimaryContainer: token(0xff00264d, 0xffd6eeff),
            error: token(0xff991155, 0xffff88bb),
            onError: token(0xffffffff, 0xff4d0025),
            errorContainer: token(0xffffdceb, 0xff7a0038),
            onErrorContainer: token(0xff52002a, 0xffffdceb),
          )
        : standard;
    final base = ThemeData(
      colorScheme: scheme,
      fontFamily: StitchType.textFamily,
      useMaterial3: true,
      extensions: [ConferenceAppearance(colourBlind: colourBlind)],
    );
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        elevation: 0,
        height: 56,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => _textTheme(base.textTheme).labelSmall?.copyWith(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      textTheme: _textTheme(base.textTheme),
    );
  }
}
