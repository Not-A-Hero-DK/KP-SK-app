import 'dart:async';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../backend/api_models.dart';
import '../programme/programme.dart';
import '../programme/programme_screen.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.edition,
    required this.controller,
    required this.onProgramme,
    required this.onSavedProgramme,
    required this.onMap,
    this.onUpdates,
    this.onOffline,
    this.active = true,
    this.now = DateTime.now,
  });

  final ConferenceEdition edition;
  final ProgrammeController controller;
  final VoidCallback onProgramme;
  final VoidCallback onSavedProgramme;
  final VoidCallback onMap;
  final VoidCallback? onUpdates;
  final VoidCallback? onOffline;
  final bool active;
  final DateTime Function() now;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

typedef _Slot = ({Activity activity, ProgrammeSession session});

class _TodayScreenState extends State<TodayScreen> with WidgetsBindingObserver {
  bool _suspended = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_scheduleChanged);
    _scheduleTick();
  }

  @override
  void didUpdateWidget(covariant TodayScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_scheduleChanged);
      widget.controller.addListener(_scheduleChanged);
    }
    _scheduleTick();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _suspended =
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    _scheduleChanged();
  }

  void _scheduleChanged() {
    setState(() {});
    _scheduleTick();
  }

  void _scheduleTick() {
    _timer?.cancel();
    if (!widget.active || _suspended) return;
    final instant = widget.now();
    final local = widget.edition.eventTime(instant);
    final during = widget.edition.isDuringConference(instant);
    // Refresh on the next wall-clock minute, or midnight outside the event.
    // Also honor session boundaries finer than a minute.
    var delay = during
        ? Duration(
            microseconds:
                Duration.microsecondsPerMinute -
                instant.microsecondsSinceEpoch % Duration.microsecondsPerMinute,
          )
        : DateTime.utc(
            local.year,
            local.month,
            local.day + 1,
          ).difference(local);
    if (during && widget.controller.schedulePublished != false) {
      for (final activity in widget.controller.activities) {
        for (final session in activity.sessions) {
          for (final boundary in [session.start, session.end]) {
            final remaining = boundary.difference(instant);
            if (remaining > Duration.zero && remaining < delay) {
              delay = remaining;
            }
          }
        }
      }
    }
    _timer = Timer(delay, _scheduleChanged);
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller.removeListener(_scheduleChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final controller = widget.controller;
    final edition = widget.edition;
    final instant = widget.now();
    final local = edition.eventTime(instant);
    final during = edition.isDuringConference(instant);
    final clock = DateFormat.Hm(strings.localeName);
    final date = DateFormat.EEEE(strings.localeName);
    final day = edition.eventDay(instant);
    final first = switch (edition.eventStartsOn) {
      final start? => DateTime.utc(edition.year, start.month, start.day),
      null => null,
    };
    final end = switch (edition.eventEndsBefore) {
      final finish? => DateTime.utc(edition.year, finish.month, finish.day),
      null => null,
    };
    final after = end != null && !day.isBefore(end);
    final nowEmpty = after
        ? strings.todayEventEnded
        : !during
        ? strings.todayNothingOnNow
        : strings.nothingCurrentlyScheduled;
    final hasVisibleFeed =
        controller.schedulePublished != false &&
        controller.activities.isNotEmpty;
    final nextLocalHour = DateTime.utc(
      local.year,
      local.month,
      local.day,
      local.hour + 1,
    );
    final followingLocalHour = nextLocalHour.add(const Duration(hours: 1));
    final nextHour = nextLocalHour.subtract(edition.eventTimeOffset);
    final followingHour = followingLocalHour.subtract(edition.eventTimeOffset);
    final canShowSchedule =
        during &&
        controller.schedulePublished != false &&
        (hasVisibleFeed ||
            (!controller.loading &&
                !controller.loadFailed &&
                controller.isLive));
    final nextEmpty = first != null && day.isBefore(first)
        ? strings.todayCheckBackOn(
            DateFormat.yMMMMEEEEd(strings.localeName).format(first),
          )
        : canShowSchedule
        ? strings.todayNothingComingUp
        : strings.todayNoUpcoming;
    final slots =
        <_Slot>[
          if (canShowSchedule)
            for (final activity in controller.activities)
              if (activity.programmeItem.approved)
                for (final session in activity.sessions)
                  if (session.end.isAfter(session.start))
                    (activity: activity, session: session),
        ]..sort((a, b) {
          final timeOrder = a.session.start.compareTo(b.session.start);
          if (timeOrder != 0) return timeOrder;
          final titleOrder = a.activity.title.compareTo(b.activity.title);
          return titleOrder != 0
              ? titleOrder
              : a.session.location.compareTo(b.session.location);
        });
    final running = slots
        .where(
          (slot) =>
              !slot.session.start.isAfter(instant) &&
              slot.session.end.isAfter(instant),
        )
        .toList();
    final upcoming = slots.where((slot) {
      final start = slot.session.start;
      return !start.isBefore(nextHour) && start.isBefore(followingHour);
    }).toList();
    final localRange = [
      clock.format(nextLocalHour),
      clock.format(followingLocalHour.subtract(const Duration(minutes: 1))),
    ].join('–');

    return ListView(
      key: const Key('today-scroll'),
      children: [
        ColoredBox(
          color: scheme.surfaceContainerLow,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _heading(
                            strings.appTitle,
                            theme.textTheme.headlineSmall,
                          ),
                          Text(
                            during
                                ? strings.todayLocalTime(
                                    date.format(local),
                                    clock.format(local),
                                  )
                                : strings.mainVenue,
                            style: StitchType.mono(theme.textTheme.labelMedium)
                                .copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    if (widget.onUpdates != null)
                      IconButton(
                        key: const Key('today-event-updates'),
                        tooltip: strings.guideEventUpdates,
                        onPressed: widget.onUpdates,
                        icon: const Icon(Icons.notifications_none_rounded),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (during && controller.loadFailed)
                _TodayNotice(
                  icon: Icons.cloud_off_outlined,
                  text: hasVisibleFeed
                      ? strings.cachedProgrammeRefreshFailed
                      : strings.liveProgrammeError,
                  action: hasVisibleFeed && widget.onOffline != null
                      ? TextButton(
                          onPressed: widget.onOffline,
                          child: Text(strings.offlineGuideTitle),
                        )
                      : TextButton(
                          onPressed: controller.refresh,
                          child: Text(strings.retry),
                        ),
                )
              else if (during && controller.loading && !hasVisibleFeed)
                _TodayNotice(
                  icon: Icons.schedule_outlined,
                  text: strings.loadingLiveProgramme,
                )
              else if (during && controller.schedulePublished == false)
                _TodayNotice(
                  icon: Icons.schedule_outlined,
                  text: strings.scheduleNotPublished,
                )
              else if (during && !hasVisibleFeed && !controller.isLive)
                _TodayNotice(
                  icon: Icons.cloud_off_outlined,
                  text: strings.programmeBackendUnavailable,
                ),
              _TodaySection(
                heading: strings.happeningNow,
                surfaceKey: const Key('today-now-surface'),
                caption: canShowSchedule
                    ? NumberFormat.decimalPattern(strings.localeName)
                          .format(running.length)
                    : null,
                captionDescription: strings.programmeSessionCount(
                  running.length,
                ),
                items: running,
                emptyText: nowEmpty,
                instant: instant,
                edition: edition,
                controller: controller,
              ),
              const SizedBox(height: 20),
              _TodaySection(
                heading: strings.todayComingUp,
                surfaceKey: const Key('today-upcoming-surface'),
                caption: canShowSchedule ? localRange : null,
                items: upcoming,
                emptyText: nextEmpty,
                edition: edition,
                controller: controller,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: widget.onProgramme,
                icon: const Icon(Icons.event_note_outlined),
                label: Text(strings.browseProgramme),
              ),
              const SizedBox(height: 8),
              _TodayPair(
                minWidth: 340,
                gap: 8,
                first: OutlinedButton.icon(
                  key: const Key('today-schedule-shortcut'),
                  onPressed: widget.onSavedProgramme,
                  icon: const Icon(Icons.star_outline_rounded),
                  label: Text(strings.mySchedule),
                ),
                second: OutlinedButton.icon(
                  key: const Key('today-map-shortcut'),
                  onPressed: widget.onMap,
                  icon: const Icon(Icons.map_outlined),
                  label: Text(strings.todayMapShortcut),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                strings.todayOfflineStarHint,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Widget _heading(String label, TextStyle? style) =>
    Semantics(header: true, child: Text(label, style: style));

class _TodaySection extends StatelessWidget {
  const _TodaySection({
    required this.heading,
    required this.surfaceKey,
    required this.caption,
    required this.items,
    required this.emptyText,
    required this.edition,
    required this.controller,
    this.instant,
    this.captionDescription,
  });

  final String heading;
  final Key surfaceKey;
  final String? caption;
  final String? captionDescription;
  final String emptyText;
  final List<_Slot> items;
  final DateTime? instant;
  final ConferenceEdition edition;
  final ProgrammeController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = instant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            _heading(heading, theme.textTheme.headlineSmall),
            if (caption case final value?)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Text(
                    value,
                    semanticsLabel: captionDescription,
                    style: StitchType.mono(theme.textTheme.labelMedium),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Material(
          key: surfaceKey,
          color: items.isEmpty
              ? scheme.surfaceContainerLow
              : scheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: items.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.calendar_today_outlined,
                          color: scheme.onSurfaceVariant,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          emptyText,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final slot in items)
                      ProgrammeActivityRow(
                        key: ObjectKey(slot.session),
                        activity: slot.activity,
                        edition: edition,
                        controller: controller,
                        session: slot.session,
                        visibleSessionCount: 1,
                        showConflict: false,
                        showEndTime: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                        ),
                        elapsedFraction: now == null
                            ? null
                            : now
                                      .difference(slot.session.start)
                                      .inMicroseconds /
                                  slot.session.end
                                      .difference(slot.session.start)
                                      .inMicroseconds,
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _TodayNotice extends StatelessWidget {
  const _TodayNotice({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(text), ?action],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stack the shortcuts if space or text scaling makes two columns cramped.
class _TodayPair extends StatelessWidget {
  const _TodayPair({
    required this.minWidth,
    required this.gap,
    required this.first,
    required this.second,
  });

  final double minWidth, gap;
  final Widget first, second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      if (box.maxWidth < minWidth * math.max(1, scale)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            first,
            SizedBox(height: gap),
            second,
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: first),
          SizedBox(width: gap),
          Expanded(child: second),
        ],
      );
    },
  );
}
