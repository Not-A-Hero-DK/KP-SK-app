import 'package:material_ui/material_ui.dart';

import 'kp_event_time.dart';

// Edition colours live here; component roles are derived in theme().
class ConferenceBrand {
  const ConferenceBrand({
    required this.navy,
    required this.blue,
    required this.muted,
    required this.red,
    required this.black,
    required this.white,
    this.areaTints = const {},
    this.accessibleAreaAnchors = const {},
    this.spaceArtwork = false,
    this.darkFocusColour,
  });

  static const kp27 = ConferenceBrand(
    navy: Color(0xff000d2a),
    blue: Color(0xff256292),
    muted: Color(0xff698ca7),
    red: Color(0xffff0000),
    black: Color(0xff000000),
    white: Color(0xffffffff),
    areaTints: kp27AreaTints,
    accessibleAreaAnchors: {
      // From Paul Tol's vibrant qualitative palette:
      // https://sronpersonalpages.nl/~pault/data/colourschemes.pdf
      // These are tint anchors; names remain visible independent of their hue.
      'recreational': Color(0xffee3377),
      'operation': Color(0xffee7733),
      'engineering': Color(0xff009988),
      'navigation': Color(0xffbbbbbb),
      'research': Color(0xff0077bb),
    },
    spaceArtwork: true,
    darkFocusColour: Color(0xff7bb3e0),
  );

  // Official programme page Area card colours (light values).
  static const kp27AreaTints = <String, Color>{
    'recreational': Color(0xffddcce2),
    'operation': Color(0xfff3b0b0),
    'engineering': Color(0xffc7e9c5),
    'navigation': Color(0xfff5eac1),
    'research': Color(0xffc0d8e9),
  };

  final Color navy, blue, muted, red, black, white;
  final Map<String, Color> areaTints;
  final Map<String, Color> accessibleAreaAnchors;
  final bool spaceArtwork;
  final Color? darkFocusColour;
}

abstract final class StitchType {
  static const displayFamily = 'Exo 2';
  static const textFamily = 'Montserrat';
  static const monoFamily = 'Montserrat';

  static TextStyle mono(TextStyle? base) =>
      (base ?? const TextStyle()).copyWith(
        fontFamily: monoFamily,
        fontFeatures: const [FontFeature.tabularFigures()],
        fontSize: 13,
        height: 18 / 13,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
      );
}

class ConferenceAppearance extends ThemeExtension<ConferenceAppearance> {
  const ConferenceAppearance({
    required this.colourBlind,
    this.showBadgeText = true,
    this.brand = ConferenceBrand.kp27,
  });

  final bool colourBlind;
  final bool showBadgeText;
  final ConferenceBrand brand;

  Color? areaTint(String value, Brightness brightness) {
    final key = value.trim().toLowerCase();
    if (!colourBlind) return brand.areaTints[key];
    final anchor = brand.accessibleAreaAnchors[key];
    if (anchor == null) return null;
    final dark = brightness == Brightness.dark;
    return Color.lerp(
      dark ? brand.navy : brand.white,
      anchor,
      dark ? .40 : .23,
    );
  }

  @override
  ConferenceAppearance copyWith({bool? colourBlind, bool? showBadgeText}) =>
      ConferenceAppearance(
        colourBlind: colourBlind ?? this.colourBlind,
        showBadgeText: showBadgeText ?? this.showBadgeText,
        brand: brand,
      );

  @override
  ConferenceAppearance lerp(ConferenceAppearance? other, double t) =>
      other == null || t < .5 ? this : other;
}

class ConferenceEdition {
  const ConferenceEdition({
    required this.year,
    this.brand = ConferenceBrand.kp27,
    required this.eventTimeOffset,
    this.eventTimeZone,
    this.eventStartsOn,
    this.eventEndsBefore,
  });

  static const kp2027 = ConferenceEdition(
    year: 2027,

    // KP27 is in CET; other dates still use Danish summer-time rules.
    eventTimeOffset: kp27EventOffset,
    eventTimeZone: kp27EventTimeZone,
    eventStartsOn: (month: 3, day: 4),
    eventEndsBefore: (month: 3, day: 8),
  );

  final int year;
  final ConferenceBrand brand;
  final Duration eventTimeOffset;
  final String? eventTimeZone;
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

  /// Conference wall-clock fields for display and day grouping only.
  /// Keep the original instant for scheduling, sync and calendar exports.
  DateTime eventTime(DateTime instant) {
    final zone = eventTimeZone;
    return zone == null
        ? instant.toUtc().add(eventTimeOffset)
        : conferenceWallTime(instant, zone);
  }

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
      headlineLarge: style(
        base.headlineLarge,
        24,
        30,
        bold,
        family: StitchType.displayFamily,
        spacing: -.2,
      ),
      headlineMedium: style(
        base.headlineMedium,
        24,
        30,
        bold,
        family: StitchType.displayFamily,
        spacing: -.2,
      ),
      headlineSmall: style(
        base.headlineSmall,
        20,
        26,
        bold,
        family: StitchType.displayFamily,
      ),
      titleLarge: style(
        base.titleLarge,
        18,
        24,
        bold,
        family: StitchType.displayFamily,
      ),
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

  ThemeData theme(
    Brightness brightness, {
    bool colourBlind = false,
    bool showBadgeText = true,
  }) {
    final dark = brightness == Brightness.dark;
    final ink = dark ? brand.white : brand.navy;
    final paper = dark ? brand.navy : brand.white;
    Color tint(Color colour, double amount) =>
        Color.lerp(paper, colour, amount)!;
    // Alternate controls use Tol-inspired blue and warm amber, with light
    // and dark variants tuned independently for the app's foregrounds.
    final accessibleBlue = dark
        ? const Color(0xff88ccee)
        : const Color(0xff004488);
    final emphasis = colourBlind
        ? tint(accessibleBlue, dark ? .23 : .12)
        : dark
        ? tint(brand.muted, .40)
        : tint(brand.blue, .18);
    final primary = colourBlind
        ? accessibleBlue
        : dark
        ? Color.lerp(brand.muted, brand.white, .32)!
        : brand.blue;
    final error = colourBlind
        ? (dark ? const Color(0xffffcc83) : const Color(0xff763b00))
        : dark
        ? Color.lerp(brand.red, brand.white, .65)!
        : Color.lerp(brand.red, brand.black, .32)!;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: brand.blue,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: paper,
          primaryContainer: emphasis,
          onPrimaryContainer: ink,
          secondary: dark ? primary : brand.blue,
          onSecondary: paper,
          secondaryContainer: tint(brand.muted, .18),
          onSecondaryContainer: ink,
          surface: paper,
          surfaceDim: tint(brand.muted, dark ? 0 : .18),
          surfaceBright: tint(brand.muted, dark ? .27 : 0),
          surfaceContainerLowest: paper,
          surfaceContainerLow: tint(brand.muted, dark ? .08 : .055),
          surfaceContainer: tint(brand.muted, dark ? .12 : .085),
          surfaceContainerHigh: tint(brand.muted, dark ? .18 : .12),
          surfaceContainerHighest: tint(brand.muted, dark ? .24 : .17),
          onSurface: ink,
          onSurfaceVariant: Color.lerp(ink, brand.muted, .32)!,
          outline: Color.lerp(ink, brand.muted, .67)!,
          outlineVariant: tint(brand.muted, dark ? .42 : .36),
          error: error,
          onError: paper,
          errorContainer: colourBlind
              ? (dark ? const Color(0xff4a2800) : const Color(0xfffff0d7))
              : tint(brand.red, dark ? .25 : .10),
          onErrorContainer: ink,
        );
    final focusColour = colourBlind
        ? (dark ? const Color(0xffddaa33) : const Color(0xff733b00))
        : dark
        ? brand.darkFocusColour ?? scheme.primary
        : brand.blue;
    final focusSide = WidgetStateProperty.resolveWith<BorderSide?>(
      (states) =>
          !states.contains(WidgetState.disabled) &&
              states.contains(WidgetState.focused)
          ? BorderSide(width: 3, color: focusColour)
          : null,
    );
    final base = ThemeData(
      colorScheme: scheme,
      fontFamily: StitchType.textFamily,
      useMaterial3: true,
      extensions: [
        ConferenceAppearance(
          colourBlind: colourBlind,
          showBadgeText: showBadgeText,
          brand: brand,
        ),
      ],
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
        style:
            FilledButton.styleFrom(
              foregroundColor: colourBlind ? scheme.onPrimary : brand.white,
              disabledForegroundColor: scheme.onSurfaceVariant,
              overlayColor: Colors.transparent,
              minimumSize: const Size(48, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ).copyWith(
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) {
                  return scheme.surfaceContainerHighest;
                }
                if (colourBlind) {
                  final amount = states.contains(WidgetState.pressed)
                      ? .17
                      : states.contains(WidgetState.hovered)
                      ? .09
                      : 0.0;
                  final shade = dark ? brand.black : scheme.onPrimary;
                  return Color.lerp(accessibleBlue, shade, amount);
                }
                // Keep the original bright red for accents. Its white-text
                // contrast is too low for the filled button's regular label.
                final shade = states.contains(WidgetState.pressed)
                    ? .34
                    : states.contains(WidgetState.hovered)
                    ? .26
                    : .20;
                return Color.lerp(brand.red, brand.black, shade);
              }),
              side: focusSide,
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ).copyWith(side: focusSide),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom().copyWith(side: focusSide),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        elevation: 0,
        height: 56,
        indicatorColor: scheme.primary,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimary
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => _textTheme(base.textTheme).labelSmall?.copyWith(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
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
