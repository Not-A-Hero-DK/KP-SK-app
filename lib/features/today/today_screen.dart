import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/conference_page_header.dart';
import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../backend/api_models.dart';
import '../programme/programme.dart';
import '../programme/programme_screen.dart';
import '../venue/venue_wifi.dart';
import 'today_announcements.dart';
import 'today_news_card.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.edition,
    required this.controller,
    this.announcements = const [],
    this.dismissedNewsIds = const {},
    this.onDismissNews,
    this.onAboutApp,
    this.onUpdates,
    this.active = true,
    this.now = DateTime.now,
  });

  final ConferenceEdition edition;
  final ProgrammeController controller;
  final List<TodayAnnouncement> announcements;
  final Set<String> dismissedNewsIds;
  final ValueChanged<String>? onDismissNews;
  final VoidCallback? onAboutApp;
  final VoidCallback? onUpdates;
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

    final currentAnnouncement = widget.announcements
        .where((item) => !widget.dismissedNewsIds.contains('feed:${item.id}'))
        .firstOrNull;
    final welcomeId = 'welcome:kp-${edition.year}:v1';
    final wifiId = 'venue-wifi:kp-${edition.year}:v1';
    final newsId = currentAnnouncement != null
        ? 'feed:${currentAnnouncement.id}'
        : widget.onAboutApp != null &&
              !widget.dismissedNewsIds.contains(welcomeId)
        ? welcomeId
        : null;

    return ListView(
      key: const Key('today-scroll'),
      children: [
        ConferencePageHeader(
          brand: edition.brand,
          title: strings.appTitle,
          trailing: widget.onUpdates == null
              ? null
              : IconButton(
                  key: const Key('today-event-updates'),
                  tooltip: strings.guideEventUpdates,
                  style: IconButton.styleFrom(
                    foregroundColor: edition.brand.white,
                  ),
                  onPressed: widget.onUpdates,
                  icon: const Icon(Icons.notifications_none_rounded),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (newsId != null) ...[
                TodayNewsCard(
                  key: ValueKey(newsId),
                  brand: edition.brand,
                  label: currentAnnouncement == null
                      ? strings.todayWelcomeLabel
                      : strings.todayNewsLabel,
                  title:
                      currentAnnouncement?.title ?? strings.todayWelcomeTitle,
                  body: currentAnnouncement?.body ?? strings.todayWelcomeBody,
                  closeLabel: strings.todayDismissNews,
                  onDismiss: widget.onDismissNews == null
                      ? null
                      : () => widget.onDismissNews!(newsId),
                  actionLabel: currentAnnouncement == null
                      ? strings.guideAbout
                      : null,
                  onAction: currentAnnouncement == null
                      ? widget.onAboutApp
                      : null,
                ),
                const SizedBox(height: 20),
              ],
              if (edition.year == 2027 &&
                  !widget.dismissedNewsIds.contains(wifiId)) ...[
                TodayNewsCard(
                  key: ValueKey(wifiId),
                  brand: edition.brand,
                  icon: Icons.wifi,
                  label: strings.todayNewsLabel,
                  title: strings.venueWifiTitle,
                  body: venueWifiDetails(strings),
                  closeLabel: strings.venueWifiDismiss,
                  dismissKey: const Key('today-dismiss-wifi'),
                  onDismiss: widget.onDismissNews == null
                      ? null
                      : () => widget.onDismissNews!(wifiId),
                ),
                const SizedBox(height: 20),
              ],
              if (during && controller.loadFailed)
                _TodayNotice(
                  icon: Icons.cloud_off_outlined,
                  text: hasVisibleFeed
                      ? strings.cachedProgrammeRefreshFailed
                      : strings.liveProgrammeError,
                  action: TextButton(
                    onPressed: controller.loading ? null : controller.refresh,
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
              if (during) ...[
                Text(
                  strings.todayLocalTime(
                    date.format(local),
                    clock.format(local),
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
              ],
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
