import 'dart:async';

import 'package:flutter/rendering.dart' show RenderStack;
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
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
  String? _selectedNewsId;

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

    final welcomeId = 'welcome:kp-${edition.year}:v1';
    final wifiId = 'venue-wifi:kp-${edition.year}:v1';
    final remoteWelcomeId = 'kp${edition.year % 100}-app-note-v1';
    final remoteWifiId = 'kp${edition.year % 100}-venue-wifi-v1';
    final language = Localizations.localeOf(context).languageCode;
    final remoteWelcome = widget.announcements
        .where((item) => item.id == remoteWelcomeId)
        .firstOrNull;
    final remoteWifi = widget.announcements
        .where((item) => item.id == remoteWifiId)
        .firstOrNull;
    final news = [
      for (final item in widget.announcements)
        if (item.id != remoteWelcomeId && item.id != remoteWifiId)
          (
            id: 'feed:${item.id}',
            label: strings.todayNewsLabel,
            title: item.titleFor(language),
            body: item.bodyFor(language),
          ),
      if (widget.onAboutApp != null || remoteWelcome != null)
        (
          id: welcomeId,
          label: strings.todayWelcomeLabel,
          title: remoteWelcome?.titleFor(language) ?? strings.todayWelcomeTitle,
          body: remoteWelcome?.bodyFor(language) ?? strings.todayWelcomeBody,
        ),
      if (edition.year == 2027)
        (
          id: wifiId,
          label: strings.todayNewsLabel,
          title: remoteWifi?.titleFor(language) ?? strings.venueWifiTitle,
          body: remoteWifi?.bodyFor(language) ?? venueWifiDetails(strings),
        ),
    ].where((item) => !widget.dismissedNewsIds.contains(item.id)).toList();
    final index = news.indexWhere((item) => item.id == _selectedNewsId);
    final selected = index < 0 ? 0 : index;
    void move(int delta) {
      final next = selected + delta;
      if (next >= 0 && next < news.length) {
        setState(() {
          _selectedNewsId = news[next].id;
        });
      }
    }

    void dismiss(String id) {
      // Prefer the next card at this position, or the preceding one at the end.
      final remaining = news.where((item) => item.id != id).toList();
      _selectedNewsId = selected == 0 || remaining.isEmpty
          ? null
          : remaining[selected.clamp(0, remaining.length - 1)].id;
      widget.onDismissNews?.call(id);
    }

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
              if (news.isNotEmpty) ...[
                _TodayNewsCarousel(
                  index: selected,
                  count: news.length,
                  onMove: move,
                  buildCard: (cardIndex, navigate) {
                    final card = news[cardIndex];
                    return TodayNewsCard(
                      key: ValueKey(card.id),
                      brand: edition.brand,
                      icon: card.id == wifiId
                          ? Icons.wifi
                          : Icons.rocket_launch_outlined,
                      label: card.label,
                      title: card.title,
                      body: card.body,
                      closeLabel: card.id == wifiId
                          ? strings.venueWifiDismiss
                          : strings.todayDismissNews,
                      dismissKey: Key(
                        card.id == wifiId
                            ? 'today-dismiss-wifi'
                            : 'today-dismiss-news',
                      ),
                      onDismiss: widget.onDismissNews == null
                          ? null
                          : () => dismiss(card.id),
                      actionLabel: card.id == welcomeId
                          ? strings.guideAbout
                          : null,
                      onAction: card.id == welcomeId ? widget.onAboutApp : null,
                      navigation: _NewsNavigation(
                        index: cardIndex,
                        count: news.length,
                        previous: cardIndex > 0 ? () => navigate(-1) : null,
                        next: cardIndex + 1 < news.length
                            ? () => navigate(1)
                            : null,
                      ),
                    );
                  },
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

class _TodayNewsCarousel extends StatefulWidget {
  const _TodayNewsCarousel({
    required this.index,
    required this.count,
    required this.onMove,
    required this.buildCard,
  });

  final int index, count;
  final ValueChanged<int> onMove;
  final Widget Function(int index, ValueChanged<int> navigate) buildCard;

  @override
  State<_TodayNewsCarousel> createState() => _TodayNewsCarouselState();
}

class _TodayNewsCarouselState extends State<_TodayNewsCarousel>
    with SingleTickerProviderStateMixin {
  // A positive value means the next card is being revealed.
  late final _position = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );
  bool _settling = false;

  bool _canMove(int delta) =>
      widget.index + delta >= 0 && widget.index + delta < widget.count;

  Future<void> _settle(int delta) async {
    if (_settling) return;
    if (!_canMove(delta)) delta = 0;
    if (delta == 0 && _position.value == 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _position.value = 0;
      if (delta != 0) widget.onMove(delta);
      return;
    }
    _settling = true;
    final startIndex = widget.index;
    await _position.animateTo(
      delta.toDouble(),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
    if (!mounted) return;
    _settling = false;
    _position.value = 0;
    if (delta != 0 && widget.index == startIndex && _canMove(delta)) {
      widget.onMove(delta);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: widget.count < 2
              ? null
              : (details) {
                  if (_settling || width <= 0) return;
                  final next =
                      _position.value - details.delta.dx * direction / width;
                  final min = _canMove(-1) ? -1.0 : 0.0;
                  final max = _canMove(1) ? 1.0 : 0.0;
                  _position.value = next.clamp(min, max);
                },
          onHorizontalDragEnd: widget.count < 2
              ? null
              : (details) {
                  final velocity = -(details.primaryVelocity ?? 0) * direction;
                  final drag = _position.value;
                  final delta = velocity.abs() >= 350
                      ? velocity.sign.toInt()
                      : drag.abs() >= .25
                      ? drag.sign.toInt()
                      : 0;
                  unawaited(_settle(delta));
                },
          onHorizontalDragCancel: widget.count < 2
              ? null
              : () => unawaited(_settle(0)),
          child: AnimatedBuilder(
            animation: _position,
            builder: (context, _) {
              final position = reducedMotion ? 0.0 : _position.value;
              final delta = position.sign.toInt();
              return ClipRect(
                key: const Key('today-news-viewport'),
                child: _NewsCardTrack(
                  progress: position.abs(),
                  children: [
                    FractionalTranslation(
                      translation: Offset(-position * direction, 0),
                      child: widget.buildCard(
                        widget.index,
                        (delta) => unawaited(_settle(delta)),
                      ),
                    ),
                    if (delta != 0 && _canMove(delta))
                      Positioned(
                        top: 0,
                        width: width,
                        left: (delta - position) * direction * width,
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: widget.buildCard(
                              widget.index + delta,
                              (_) {},
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Both cards keep their natural height; the clipped viewport interpolates
/// between them using the same progress as the horizontal movement.
class _NewsCardTrack extends Stack {
  const _NewsCardTrack({required this.progress, required super.children})
    : super(alignment: Alignment.topLeft, clipBehavior: Clip.none);

  final double progress;

  @override
  _RenderNewsCardTrack createRenderObject(BuildContext context) =>
      _RenderNewsCardTrack(progress);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderNewsCardTrack renderObject,
  ) {
    super.updateRenderObject(context, renderObject);
    renderObject.progress = progress;
  }
}

class _RenderNewsCardTrack extends RenderStack {
  _RenderNewsCardTrack(this._progress)
    : super(alignment: Alignment.topLeft, clipBehavior: Clip.none);

  double _progress;

  set progress(double value) {
    if (_progress == value) return;
    _progress = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    // The incoming card is positioned with an explicit width and top, so its
    // natural height and the children's offsets don't depend on the clip.
    super.performLayout();
    if (childCount < 2) return;
    final from = size.height;
    final to = lastChild!.size.height;
    size = constraints.constrain(
      Size(size.width, from + (to - from) * _progress),
    );
  }
}

class _NewsNavigation extends StatelessWidget {
  const _NewsNavigation({
    required this.index,
    required this.count,
    this.previous,
    this.next,
  });

  final int index, count;
  final VoidCallback? previous, next;

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    final color = Theme.of(context).colorScheme.onSurface;
    final ltr = Directionality.of(context) == TextDirection.ltr;
    return Row(
      key: const Key('today-news-navigation'),
      children: [
        if (count > 1)
          IconButton(
            key: const Key('today-news-previous'),
            tooltip: material.previousPageTooltip,
            onPressed: previous,
            icon: Icon(
              ltr ? Icons.chevron_left : Icons.chevron_right,
              color: previous == null ? null : color,
            ),
          ),
        Expanded(
          child: Semantics(
            liveRegion: true,
            label: '${index + 1} / $count',
            child: ExcludeSemantics(
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (var i = 0; i < count; i++)
                    Container(
                      key: ValueKey('today-news-dot-$i'),
                      width: i == index ? 16 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: i == index ? color : color.withValues(alpha: .4),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (count > 1)
          IconButton(
            key: const Key('today-news-next'),
            tooltip: material.nextPageTooltip,
            onPressed: next,
            icon: Icon(
              ltr ? Icons.chevron_right : Icons.chevron_left,
              color: next == null ? null : color,
            ),
          ),
      ],
    );
  }
}
