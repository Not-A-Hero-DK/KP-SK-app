import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../backend/api_models.dart';
import '../programme/programme.dart';
import '../programme/programme_screen.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({
    super.key,
    required this.edition,
    required this.controller,
    required this.onProgramme,
    required this.onGuide,
    required this.onMap,
    this.onOffline,
    this.now = DateTime.now,
  });

  final ConferenceEdition edition;
  final ProgrammeController controller;
  final VoidCallback onProgramme;
  final VoidCallback onGuide;
  final VoidCallback onMap;
  final VoidCallback? onOffline;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final strings = AppLocalizations.of(context)!;
      final theme = Theme.of(context);
      final text = theme.textTheme;
      final colours = theme.colorScheme;
      final instant = now();
      final local = edition.eventTime(instant);
      final today = edition.eventDay(instant);
      final during = edition.isDuringConference(instant);
      final from = edition.eventStartsOn;
      final firstDay = from == null
          ? today
          : DateTime.utc(edition.year, from.month, from.day);
      final days = firstDay.difference(today).inDays;
      final locale = strings.localeName;
      final clock = DateFormat.Hm(locale);
      final date = DateFormat('EEE d MMM', locale);
      final cachedAt = controller.cachedAt;
      return ListView(
        children: [
          ClipRect(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colours.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: colours.outlineVariant),
                ),
              ),
              child: CustomPaint(
                painter: _OrbitPainter(colours.primary),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, during ? 20 : 28, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            (during
                                    ? strings.todayLocalTime(
                                        date.format(local),
                                        clock.format(local),
                                      )
                                    : strings.todayWordmark(edition.year))
                                .toUpperCase(),
                            style: StitchType.mono(text.labelMedium)
                                .copyWith(color: colours.primary),
                          ),
                          if (during && cachedAt != null)
                            ActionChip(
                              tooltip: strings.offlineGuideTitle,
                              avatar: const Icon(
                                Icons.offline_pin_outlined,
                                size: 16,
                              ),
                              label: Text(
                                clock.format(edition.eventTime(cachedAt)),
                              ),
                              onPressed: onOffline,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Semantics(
                        header: true,
                        child: Text(
                          during
                              ? strings.todayConferenceDay(1 - days)
                              : strings.welcome,
                          style: text.displaySmall,
                        ),
                      ),
                      if (!during) ...[
                        const SizedBox(height: 4),
                        Text(
                          days > 0
                              ? strings.todayStartsIn(days)
                              : strings.editionWelcome,
                          style: text.bodyMedium?.copyWith(
                            color: colours.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
            child: during
                ? _during(context, instant, clock)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton.icon(
                        onPressed: onProgramme,
                        icon: const Icon(Icons.event_note_outlined),
                        label: Text(strings.browseProgramme),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        strings.todayOfflineStarHint,
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(
                          color: colours.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),
                      _heading(strings.mainEvent, text.headlineSmall),
                      const SizedBox(height: 8),
                      Card(
                        margin: EdgeInsets.zero,
                        color: colours.surfaceContainerLowest,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 12,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  EventBadge(edition: edition),
                                  Text(
                                    strings.todayMainConference,
                                    style: StitchType.mono(text.labelMedium)
                                        .copyWith(color: colours.primary),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(strings.mainVenue, style: text.titleLarge),
                              const SizedBox(height: 4),
                              Text(
                                strings.todayEventDescription,
                                style: text.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      _heading(strings.prepareForTheTrip, text.headlineSmall),
                      const SizedBox(height: 8),
                      _shortcut(
                        context,
                        title: strings.todayPractical,
                        subtitle: strings.todayPracticalSubtitle,
                        icon: Icons.map_outlined,
                        onTap: onGuide,
                      ),
                    ],
                  ),
          ),
        ],
      );
    },
  );

  Widget _during(BuildContext context, DateTime instant, DateFormat clock) {
    final theme = Theme.of(context);
    final strings = AppLocalizations.of(context)!;
    final sessions = [
      for (final activity in controller.activities)
        for (final session in activity.sessions) (activity, session),
    ]..sort((a, b) => a.$2.start.compareTo(b.$2.start));
    final next = sessions
        .where(
          (entry) =>
              controller.isSaved(entry.$1) && entry.$2.start.isAfter(instant),
        )
        .firstOrNull;
    final running = sessions
        .where(
          (entry) =>
              !entry.$2.start.isAfter(instant) && entry.$2.end.isAfter(instant),
        )
        .take(4);
    Widget sessionTile(
      Activity activity,
      ProgrammeSession session, {
      bool featured = false,
    }) {
      final start = session.localStart ?? edition.eventTime(session.start);
      final end = session.localEnd ?? edition.eventTime(session.end);
      final text = theme.textTheme;
      final body = ListTile(
        contentPadding: EdgeInsets.symmetric(horizontal: featured ? 16 : 0),
        leading: featured
            ? Icon(Icons.star_outline_rounded, color: theme.colorScheme.primary)
            : null,
        title: Text(
          activity.title,
          style: featured ? text.titleLarge : text.titleMedium,
        ),
        subtitle: Text(
          [
            '${clock.format(start)}–${clock.format(end)}',
            if (session.location.isNotEmpty) session.location,
          ].join(' · '),
          style: StitchType.mono(text.bodyMedium),
        ),
        onTap: () =>
            openActivityDetails(context, activity, edition, controller),
      );
      return featured
          ? Card(
              margin: EdgeInsets.zero,
              color: theme.colorScheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: theme.colorScheme.primary),
              ),
              child: body,
            )
          : body;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          (next == null
                  ? strings.nextSavedActivity
                  : strings.todayNewerActivity(
                      math.max(
                        1,
                        (next.$2.start.difference(instant).inSeconds / 60)
                            .ceil(),
                      ),
                    ))
              .toUpperCase(),
          theme.textTheme.labelMedium,
        ),
        const SizedBox(height: 8),
        if (next != null)
          sessionTile(next.$1, next.$2, featured: true)
        else
          Text(strings.noUpcomingSavedActivity),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: _heading(
                strings.happeningNow,
                theme.textTheme.headlineSmall,
              ),
            ),
            TextButton(
              onPressed: onProgramme,
              child: Text(strings.todayFullAgenda),
            ),
          ],
        ),
        if (running.isEmpty) Text(strings.nothingCurrentlyScheduled),
        for (final (activity, session) in running) ...[
          const Divider(height: 1),
          sessionTile(activity, session),
        ],
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, limits) {
            final map = _shortcut(
              context,
              title: strings.offlineVenueMaps,
              icon: Icons.map_outlined,
              onTap: onMap,
            );
            final help = _shortcut(
              context,
              title: strings.todaySafetyHelp,
              icon: Icons.health_and_safety_outlined,
              onTap: onGuide,
            );
            if (limits.maxWidth < 360 ||
                MediaQuery.textScalerOf(context).scale(14) > 18) {
              return Column(children: [map, const SizedBox(height: 8), help]);
            }
            return Row(
              children: [
                Expanded(child: map),
                const SizedBox(width: 8),
                Expanded(child: help),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _heading(String label, TextStyle? style) =>
      Semantics(header: true, child: Text(label, style: style));

  Widget _shortcut(
    BuildContext context, {
    required String title,
    String? subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerLowest,
      child: ListTile(
        onTap: onTap,
        title: Text(title, style: theme.textTheme.titleMedium),
        subtitle: subtitle == null ? null : Text(subtitle),
        leading: Icon(icon, color: theme.colorScheme.primary),
        trailing: subtitle == null ? null : const Icon(Icons.chevron_right),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = accent.withValues(alpha: .13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.save();
    canvas.translate(size.width - 47, 42);
    for (double angle = 0; angle < math.pi * 2; angle += .08) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 70),
        angle,
        .035,
        false,
        ink,
      );
    }
    canvas.rotate(-math.pi * 2 / 15);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 122, height: 54),
      ink,
    );
    canvas.drawCircle(
      const Offset(58, -8),
      3.5,
      Paint()..color = accent.withValues(alpha: .21),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) => oldDelegate.accent != accent;
}
