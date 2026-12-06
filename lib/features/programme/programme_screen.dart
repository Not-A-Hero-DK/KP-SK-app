import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../backend/api_models.dart';
import '../calendar/calendar_event.dart';
import '../calendar/calendar_export.dart';
import 'programme.dart';

class ProgrammeScreen extends StatefulWidget {
  const ProgrammeScreen({
    super.key,
    required this.edition,
    required this.controller,
    required this.savedOnly,
    required this.onViewChanged,
    this.active = true,
    this.now = DateTime.now,
  });

  final ConferenceEdition edition;
  final ProgrammeController controller;
  final bool savedOnly;
  final ValueChanged<bool> onViewChanged;
  final bool active;
  final DateTime Function() now;

  @override
  State<ProgrammeScreen> createState() => _ProgrammeScreenState();
}

enum _ProgrammeLayout { list, rooms, timetable }

class _ProgrammeScreenState extends State<ProgrammeScreen>
    with WidgetsBindingObserver {
  Set<DateTime> _selectedDays = {};
  Set<String> _formats = {};
  Set<String> _areas = {};
  Set<String> _rooms = {};
  bool _showHourBars = true;
  final _search = TextEditingController();
  String _query = '';
  _ProgrammeLayout _layout = _ProgrammeLayout.list;
  Timer? _clockTimer;
  bool _suspended = false;
  bool _wantsLandscape = false;
  bool _requestedLandscape = false;

  bool _isNativePhone(BuildContext context) {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return false;
    }
    final display = View.of(context).display;
    return display.size.shortestSide / display.devicePixelRatio < 600;
  }

  void _syncTimetableOrientation(bool landscape) {
    if (_wantsLandscape == landscape) return;
    _wantsLandscape = landscape;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _wantsLandscape == _requestedLandscape) return;
      _requestedLandscape = _wantsLandscape;
      unawaited(_setTimetableOrientation(_requestedLandscape));
    });
  }

  Future<void> _setTimetableOrientation(bool landscape) async {
    try {
      await SystemChrome.setPreferredOrientations(
        landscape
            ? const [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : const [],
      );
    } on PlatformException {
      // The programme remains usable using its stacked timetable.
    } on MissingPluginException {
      // Development hosts can use the stacked timetable too.
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleClockTick();
  }

  @override
  void didUpdateWidget(covariant ProgrammeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active ||
        widget.edition != oldWidget.edition ||
        widget.savedOnly != oldWidget.savedOnly) {
      _scheduleClockTick();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _suspended =
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    if (widget.active && !_suspended) setState(() {});
    _scheduleClockTick();
  }

  void _scheduleClockTick() {
    _clockTimer?.cancel();
    if (!widget.active || widget.savedOnly || _suspended) return;
    final now = widget.now();
    if (!widget.edition.isDuringConference(now)) return;
    const minute = Duration.microsecondsPerMinute;
    final wait = minute - now.microsecondsSinceEpoch % minute;
    _clockTimer = Timer(Duration(microseconds: wait), () {
      setState(() {});
      _scheduleClockTick();
    });
  }

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _selectedDays.clear();
      _formats.clear();
      _areas.clear();
      _rooms.clear();
    });
  }

  @override
  void dispose() {
    if (_requestedLandscape) unawaited(_setTimetableOrientation(false));
    _clockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: _buildProgramme,
  );

  Widget _buildProgramme(BuildContext context, Widget? child) =>
      LayoutBuilder(builder: _buildProgrammeAtWidth);

  Widget _buildProgrammeAtWidth(BuildContext context, BoxConstraints size) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final controller = widget.controller;
    final savedOnly = widget.savedOnly;
    final live = controller.isLive;
    final scoped = controller.activities;
    final saved = scoped.where(controller.isSaved).toList();
    final dates = DateFormat.EEEE(strings.localeName);
    final days =
        scoped.expand((item) => item.sessions.map(_sessionDay)).toSet().toList()
          ..sort();
    final editionStart = widget.edition.eventStartsOn;
    final editionEnd = widget.edition.eventEndsBefore;
    final dayOptions = editionStart == null || editionEnd == null
        ? days
        : [
            for (
              var date = DateTime.utc(
                widget.edition.year,
                editionStart.month,
                editionStart.day,
              );
              date.isBefore(
                DateTime.utc(
                  widget.edition.year,
                  editionEnd.month,
                  editionEnd.day,
                ),
              );
              date = date.add(const Duration(days: 1))
            )
              date,
          ];
    final formats = scoped
        .map(_formatLabel)
        .where((name) => name.isNotEmpty)
        .toSet();
    final areas = scoped
        .map(_areaLabel)
        .where((name) => name.isNotEmpty)
        .toSet();
    final rooms = scoped
        .expand(
          (activity) =>
              activity.sessions.map((session) => session.location.trim()),
        )
        .where((room) => room.isNotEmpty)
        .toSet();
    final selectedFormats = _formats.intersection(formats);
    final selectedAreas = _areas.intersection(areas);
    final showTimedViews =
        controller.schedulePublished != false && days.isNotEmpty;
    final selectedRooms = showTimedViews
        ? _rooms.intersection(rooms)
        : <String>{};

    final waitingForSchedule =
        live &&
        !controller.loading &&
        !controller.loadFailed &&
        controller.schedulePublished == false;
    final noPublishedTimes =
        live &&
        !controller.loading &&
        !controller.loadFailed &&
        !waitingForSchedule &&
        days.isEmpty &&
        scoped.isNotEmpty;
    final layout = showTimedViews && !savedOnly
        ? _layout
        : _ProgrammeLayout.list;
    final nativePhone = _isNativePhone(context);
    _syncTimetableOrientation(
      widget.active && nativePhone && layout == _ProgrammeLayout.timetable,
    );
    final selectedDays = showTimedViews
        ? _selectedDays.intersection(dayOptions.toSet())
        : <DateTime>{};
    final count =
        selectedFormats.length +
        selectedAreas.length +
        selectedRooms.length +
        selectedDays.length;
    final filtered = _query.isNotEmpty || count > 0;
    final visibleSessions = <Activity, List<ProgrammeSession>>{};
    final matches = scoped.where((item) {
      final sessions = item.sessions
          .where(
            (session) =>
                (selectedDays.isEmpty ||
                    selectedDays.contains(_sessionDay(session))) &&
                (selectedRooms.isEmpty ||
                    selectedRooms.contains(session.location.trim())),
          )
          .toList();
      visibleSessions[item] = sessions;
      return ((selectedDays.isEmpty && selectedRooms.isEmpty) ||
              sessions.isNotEmpty) &&
          (selectedFormats.isEmpty ||
              selectedFormats.contains(_formatLabel(item))) &&
          (selectedAreas.isEmpty || selectedAreas.contains(_areaLabel(item))) &&
          (!savedOnly || controller.isSaved(item)) &&
          [
            item.title,
            _formatLabel(item),
            _areaLabel(item),
            ...sessions.map((session) => session.location),
          ].any((value) => value.toLowerCase().contains(_query));
    }).toList();

    if (savedOnly) {
      matches.sort((a, b) {
        final aStart = visibleSessions[a]?.firstOrNull?.start;
        final bStart = visibleSessions[b]?.firstOrNull?.start;
        if (aStart != null && bStart != null) {
          final order = aStart.compareTo(bStart);
          if (order != 0) return order;
        } else if (aStart != bStart) {
          return aStart == null ? 1 : -1;
        }
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    }

    final now = widget.now();
    final liveViewport =
        !savedOnly && showTimedViews && widget.edition.isDuringConference(now);
    final rows = <Widget>[];
    final pastRows = <Widget>[];
    var anchoredTimeline = false;
    final stickyHours =
        showTimedViews &&
        !savedOnly &&
        layout == _ProgrammeLayout.list &&
        _showHourBars;
    void addRow(
      Activity activity, {
      ProgrammeSession? session,
      bool sessionRow = false,
      List<Widget>? into,
    }) {
      (into ?? rows).add(
        ProgrammeActivityRow(
          key: sessionRow && session != null
              ? ValueKey((activity.id, session.start, session.location))
              : null,
          activity: activity,
          edition: widget.edition,
          controller: controller,
          session: session,
          visibleSessionCount: sessionRow
              ? 1
              : visibleSessions[activity]?.length ?? 0,
          showConflict: savedOnly && controller.hasConflict(activity),
          chronological: !savedOnly && layout == _ProgrammeLayout.list,
          roomGrouped: layout == _ProgrammeLayout.rooms,
          contentPadding: !savedOnly && layout != _ProgrammeLayout.timetable
              ? const EdgeInsets.symmetric(horizontal: 16)
              : EdgeInsets.zero,
        ),
      );
    }

    if (controller.loading && scoped.isEmpty) {
      rows.add(const _ProgrammeSkeleton());
    } else if (layout == _ProgrammeLayout.timetable) {
      final scheduled = [
        for (final activity in matches)
          for (final session in visibleSessions[activity]!)
            (activity: activity, session: session),
      ]..sort((a, b) => a.session.start.compareTo(b.session.start));
      for (final date
          in scheduled.map((slot) => _sessionDay(slot.session)).toSet()) {
        rows.add(
          _RoomTimetable(
            key: ValueKey(date),
            sessions: [
              for (final slot in scheduled)
                if (_sessionDay(slot.session) == date) slot,
            ],
            edition: widget.edition,
            controller: controller,
          ),
        );
      }

      final unscheduled = matches.where(
        (activity) => activity.sessions.isEmpty,
      );
      if (unscheduled.isNotEmpty) {
        rows.add(_ProgrammeGroupTitle(strings.activitiesWithoutTimes));
        for (final activity in unscheduled) {
          addRow(activity);
        }
      }
    } else if (layout == _ProgrammeLayout.rooms) {
      final byRoom = <String, List<_TimetableSlot>>{};
      for (final activity in matches) {
        for (final session in visibleSessions[activity]!) {
          byRoom.putIfAbsent(session.location.trim(), () => []).add((
            activity: activity,
            session: session,
          ));
        }
      }
      final roomNames = byRoom.keys.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      for (final room in roomNames) {
        rows.add(
          _ProgrammeViewBand(
            room.isEmpty ? strings.unpublishedRoom : room,
            brand: widget.edition.brand,
          ),
        );
        final sessions = byRoom[room]!
          ..sort((a, b) => a.session.start.compareTo(b.session.start));
        for (final slot in sessions) {
          addRow(slot.activity, session: slot.session, sessionRow: true);
        }
      }
      final unscheduled = matches.where(
        (activity) => activity.sessions.isEmpty,
      );
      if (unscheduled.isNotEmpty) {
        rows.add(_ProgrammeGroupTitle(strings.activitiesWithoutTimes));
        for (final activity in unscheduled) {
          addRow(activity);
        }
      }
    } else if (showTimedViews && !savedOnly) {
      final slots = [
        for (final activity in matches)
          for (final session in visibleSessions[activity]!)
            (activity: activity, session: session),
      ]..sort((a, b) => a.session.start.compareTo(b.session.start));
      anchoredTimeline = !filtered && slots.isNotEmpty && liveViewport;

      void appendSections(
        Iterable<_TimetableSlot> sessions,
        List<Widget> destination, {
        DateTime? skipDayHeading,
      }) {
        final hoursByDay = <DateTime, Map<DateTime, List<_TimetableSlot>>>{};
        for (final slot in sessions) {
          final start = _startTime(slot.session, widget.edition);
          final date = DateTime.utc(start.year, start.month, start.day);
          final hour = DateTime.utc(
            start.year,
            start.month,
            start.day,
            start.hour,
          );
          hoursByDay
              .putIfAbsent(date, () => {})
              .putIfAbsent(hour, () => [])
              .add(slot);
        }
        final clock = DateFormat.Hm(strings.localeName);
        for (final entry in hoursByDay.entries) {
          if (entry.key != skipDayHeading) {
            destination.add(_ProgrammeGroupTitle(dates.format(entry.key)));
          }
          for (final block in entry.value.entries) {
            final groupRows = stickyHours ? <Widget>[] : destination;
            for (final slot in block.value) {
              addRow(
                slot.activity,
                session: slot.session,
                sessionRow: true,
                into: groupRows,
              );
            }
            if (stickyHours) {
              destination.add(
                _ProgrammeHourBlock(
                  weekday: dates.format(entry.key),
                  hour: clock.format(block.key),
                  background: widget.edition.brand.blue,
                  foreground: widget.edition.brand.white,
                  rows: groupRows,
                ),
              );
            }
          }
        }
      }

      if (anchoredTimeline) {
        bool finished(_TimetableSlot slot) =>
            slot.session.end.isAfter(slot.session.start) &&
            !slot.session.end.isAfter(now);
        appendSections(slots.where(finished), pastRows);
        appendSections(
          slots.where((slot) => !finished(slot)),
          rows,
          skipDayHeading: widget.edition.eventDay(now),
        );
      } else {
        appendSections(slots, rows);
      }
      final unscheduled = matches.where(
        (activity) => activity.sessions.isEmpty,
      );
      if (unscheduled.isNotEmpty) {
        rows.add(_ProgrammeGroupTitle(strings.activitiesWithoutTimes));
        for (final activity in unscheduled) {
          addRow(activity);
        }
      }
    } else {
      String? previousGroup;
      for (final activity in matches) {
        final session = visibleSessions[activity]!.firstOrNull;
        if (savedOnly) {
          final group = session == null
              ? strings.unscheduledFavourites
              : strings.savedSessionsDate(dates.format(_sessionDay(session)));
          if (previousGroup != group) {
            rows.add(_ProgrammeGroupTitle(group));
            previousGroup = group;
          }
        }
        addRow(activity, session: session);
      }
    }

    final allTab = strings.programmeAllTab;
    final scheduleTab = strings.programmeSavedTab(saved.length);
    final wideToolbar =
        size.maxWidth >= 740 && MediaQuery.textScalerOf(context).scale(14) < 19;
    final programmeTabs = _ProgrammeSwitch(
      allLabel: allTab,
      savedLabel: scheduleTab,
      savedOnly: savedOnly,
      onChanged: widget.onViewChanged,
    );
    final largeToolbar = MediaQuery.textScalerOf(context).scale(14) >= 21;
    final searchField = TextField(
      controller: _search,
      decoration: InputDecoration(
        hintText: strings.searchProgramme,
        prefixIcon: const Icon(Icons.search),
        filled: true,
        fillColor: theme.colorScheme.surfaceContainerLowest,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        border: _programmeInputBorder(theme.colorScheme.outlineVariant),
        enabledBorder: _programmeInputBorder(theme.colorScheme.outlineVariant),
        focusedBorder: _programmeInputBorder(theme.colorScheme.primary),
      ),
      textInputAction: TextInputAction.search,
      onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
    );
    final filterLabel = count > 0
        ? strings.activeProgrammeFilters(count)
        : strings.programmeFilterButton;
    final canFilter = showTimedViews || formats.isNotEmpty || areas.isNotEmpty;
    void openFilters() => _openFilters(
      areas,
      formats,
      rooms,
      showTimedViews ? dayOptions : const [],
      selectedDays,
      centered: size.maxWidth >= 740,
      groupingAvailable:
          showTimedViews && !savedOnly && layout == _ProgrammeLayout.list,
    );
    final viewButton = PopupMenuButton<_ProgrammeLayout>(
      key: const Key('programme-view-menu'),
      tooltip: strings.programmeViewMenu,
      position: PopupMenuPosition.under,
      color: theme.colorScheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      style: IconButton.styleFrom(
        foregroundColor: theme.colorScheme.primary,
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      onSelected: (option) => setState(() => _layout = option),
      icon: Icon(switch (_layout) {
        _ProgrammeLayout.list => Icons.view_agenda_outlined,
        _ProgrammeLayout.rooms => Icons.meeting_room_outlined,
        _ProgrammeLayout.timetable => Icons.view_week_outlined,
      }, size: 20),
      constraints: const BoxConstraints(minWidth: 228, maxWidth: 300),
      itemBuilder: (context) => [
        for (final (option, label, icon, hint) in [
          (
            _ProgrammeLayout.list,
            strings.listView,
            Icons.view_agenda_outlined,
            strings.programmeListViewHint,
          ),
          (
            _ProgrammeLayout.rooms,
            strings.roomView,
            Icons.meeting_room_outlined,
            strings.programmeRoomViewHint,
          ),
          (
            _ProgrammeLayout.timetable,
            strings.timetable,
            Icons.screen_rotation_outlined,
            nativePhone
                ? strings.programmeLandscapeViewHint
                : strings.programmeWideViewHint,
          ),
        ])
          PopupMenuItem(
            key: ValueKey('programme-view-${option.name}'),
            value: option,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Semantics(
              selected: layout == option,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: layout == option
                      ? theme.colorScheme.primaryContainer
                      : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 19, color: theme.colorScheme.onSurface),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: layout == option
                                    ? FontWeight.w800
                                    : FontWeight.w700,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              hint,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    final filterButton = Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton.outlined(
          key: const Key('programme-filter-button'),
          tooltip: filterLabel,
          onPressed: canFilter ? openFilters : null,
          icon: const Icon(Icons.tune, size: 20),
        ),
        if (count > 0)
          PositionedDirectional(
            top: -4,
            end: -4,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Badge(
                  key: const Key('programme-filter-count'),
                  label: Text(
                    NumberFormat.decimalPattern(strings.localeName)
                        .format(count),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    final programmeQuery = largeToolbar
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              searchField,
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('programme-filter-button'),
                      onPressed: canFilter ? openFilters : null,
                      icon: const Icon(Icons.tune),
                      label: Text(filterLabel),
                    ),
                  ),
                  if (showTimedViews && !savedOnly) ...[
                    const SizedBox(width: 8),
                    viewButton,
                  ],
                ],
              ),
            ],
          )
        : Row(
            children: [
              Expanded(child: searchField),
              const SizedBox(width: 8),
              filterButton,
              if (showTimedViews && !savedOnly) ...[
                const SizedBox(width: 4),
                viewButton,
              ],
            ],
          );
    final programmeTitle = Semantics(
      header: true,
      child: Text(strings.programme, style: theme.textTheme.headlineMedium),
    );
    final fetched = controller.lastOnlineRefreshAt?.toLocal();
    final material = MaterialLocalizations.of(context);
    final fetchLabel = fetched == null
        ? strings.programmeNeverFetched
        : strings.programmeLastFetched(
            material.formatMediumDate(fetched),
            material.formatTimeOfDay(
              TimeOfDay.fromDateTime(fetched),
              alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                context,
              ),
            ),
          );
    final clockAndRefresh = Row(
      key: const Key('programme-header-clock-controls'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showTimedViews || live)
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (showTimedViews)
                  Text(
                    strings.conventionTime,
                    textAlign: TextAlign.end,
                    style: _programmeMono(theme),
                  ),
                if (live)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      fetchLabel,
                      key: const Key('programme-last-fetch'),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (live)
          IconButton(
            tooltip: controller.loading
                ? strings.loadingLiveProgramme
                : strings.refreshProgramme,
            onPressed: controller.loading ? null : controller.refresh,
            icon: Icon(controller.loading ? Icons.sync : Icons.refresh),
          ),
      ],
    );
    final wrapHeader =
        (showTimedViews || live) &&
        (size.maxWidth < 355 ||
            MediaQuery.textScalerOf(context).scale(14) >= 20);
    final header = ColoredBox(
      color: theme.colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wrapHeader) ...[
                  programmeTitle,
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: clockAndRefresh,
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(child: programmeTitle),
                      Flexible(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: clockAndRefresh,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                if (wideToolbar)
                  Row(
                    children: [
                      SizedBox(width: 312, child: programmeTabs),
                      const SizedBox(width: 16),
                      Expanded(child: programmeQuery),
                    ],
                  )
                else ...[
                  programmeTabs,
                  const SizedBox(height: 12),
                  programmeQuery,
                ],
                if (count > 0)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            for (final day in dayOptions.where(
                              selectedDays.contains,
                            ))
                              dates.format(day),
                            ...selectedAreas,
                            ...selectedFormats,
                            ...selectedRooms,
                          ].join(' · '),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: _clearFilters,
                        child: Text(strings.programmeFilterReset),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
        ],
      ),
    );

    final unavailable = !live && !savedOnly;
    final hasOverlap = savedOnly && matches.any(controller.hasConflict);
    final content = [
      if (scoped.isNotEmpty && strings.localeName != 'en')
        _ProgrammeLanguageNote(strings.programmeEnglishNotice),
      if (controller.loading && scoped.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: LinearProgressIndicator(
            semanticsLabel: strings.loadingLiveProgramme,
          ),
        ),
      if (controller.loadFailed)
        _ProgrammeCallout(
          title: strings.programmeRefreshHeading,
          body: scoped.isEmpty
              ? strings.liveProgrammeError
              : strings.cachedProgrammeRefreshFailed,
          icon: Icons.error_outline,
          tone: _ProgrammeTone.error,
          action: OutlinedButton(
            onPressed: controller.refresh,
            child: Text(strings.retry),
          ),
        ),
      if (waitingForSchedule || noPublishedTimes)
        _ProgrammeCallout(
          title: waitingForSchedule
              ? strings.scheduleNotPublished
              : strings.noTimesAndRoomsPublished,
          body: scoped.isEmpty ? null : strings.browseBeforeTimes,
          icon: Icons.schedule_outlined,
        ),
      if (hasOverlap)
        _ProgrammeCallout(
          title: strings.programmeOverlapHeading,
          body: strings.programmeOverlapBody,
          icon: Icons.warning_amber_rounded,
          tone: _ProgrammeTone.warning,
        ),
      if (unavailable)
        _ProgrammeCallout(
          title: strings.programmeUnavailableHeading,
          body: strings.programmeBackendUnavailable,
          icon: Icons.cloud_off_outlined,
        ),
      if (rows.isEmpty &&
          !anchoredTimeline &&
          !controller.loading &&
          !controller.loadFailed &&
          !unavailable &&
          !(waitingForSchedule && scoped.isEmpty && !savedOnly))
        _ProgrammeCallout(
          title: savedOnly && saved.isEmpty
              ? strings.nothingSavedHeading
              : scoped.isEmpty
              ? strings.emptyProgrammeHeading
              : strings.noMatchingProgrammeHeading,
          body: savedOnly && saved.isEmpty
              ? strings.emptySaved
              : scoped.isEmpty
              ? strings.emptyLiveProgramme
              : strings.emptyProgramme,
          icon: savedOnly && saved.isEmpty
              ? Icons.star_border_rounded
              : scoped.isEmpty
              ? Icons.event_busy_outlined
              : Icons.search_off,
          action: filtered
              ? OutlinedButton(
                  onPressed: _clearFilters,
                  child: Text(strings.clearProgrammeFilters),
                )
              : savedOnly && saved.isEmpty
              ? FilledButton(
                  onPressed: () => widget.onViewChanged(false),
                  child: Text(strings.browseProgramme),
                )
              : live
              ? OutlinedButton(
                  onPressed: controller.refresh,
                  child: Text(strings.retry),
                )
              : null,
        ),
      if (layout == _ProgrammeLayout.timetable &&
          size.maxWidth < size.maxHeight &&
          size.maxWidth < 640 &&
          rows.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Row(
            children: [
              Icon(
                Icons.screen_rotation_outlined,
                size: 19,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.programmeRotateHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ...rows,
    ];
    Widget inset(Widget child) =>
        child is _ProgrammeHourBlock ||
            child is _ProgrammeViewBand ||
            (child is ProgrammeActivityRow && child.usesAreaColourRow)
        ? child
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: child,
          );

    if (liveViewport || stickyHours) {
      // The centre sliver starts at offset zero, even when there are hundreds
      // of variable-height past rows. Negative offsets reveal past sessions;
      // rebuilding content never calls jumpTo or interferes with scrolling.
      const centre = ValueKey('programme-past-boundary-sliver');
      final nextRows = [
        if (anchoredTimeline)
          _ProgrammePastBoundary(strings.programmePastEvents),
        ...content,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Preserve the text input and keyboard focus while search/filter
          // changes switch the results below out of the anchored timeline.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: size.maxHeight < 460
                  ? size.maxHeight * .65
                  : size.maxHeight,
            ),
            child: SingleChildScrollView(primary: false, child: header),
          ),
          Expanded(
            child: anchoredTimeline
                ? CustomScrollView(
                    key: const PageStorageKey('programme-live-timeline'),
                    center: centre,
                    slivers: [
                      if (pastRows.isNotEmpty)
                        SliverList.builder(
                          itemCount: pastRows.length,
                          itemBuilder: (_, index) =>
                              inset(pastRows[pastRows.length - 1 - index]),
                        ),
                      SliverPadding(
                        key: centre,
                        padding: const EdgeInsets.only(bottom: 24),
                        sliver: SliverList.builder(
                          itemCount: nextRows.length,
                          itemBuilder: (_, index) => inset(nextRows[index]),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    key: PageStorageKey(
                      liveViewport
                          ? 'programme-live-other-views'
                          : 'programme-hour-list',
                    ),
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: content.length,
                    itemBuilder: (_, index) => inset(content[index]),
                  ),
          ),
        ],
      );
    }
    return ListView.builder(
      key: const PageStorageKey('programme'),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: content.length + 1,
      itemBuilder: (context, index) =>
          index == 0 ? header : inset(content[index - 1]),
    );
  }

  Future<void> _openFilters(
    Set<String> areas,
    Set<String> formats,
    Set<String> rooms,
    List<DateTime> days,
    Set<DateTime> selectedDays, {
    required bool centered,
    required bool groupingAvailable,
  }) async {
    Widget filters(BuildContext context) => _ProgrammeFilters(
      key: const Key('programme-filter-panel'),
      allAreas: areas.toList()..sort(),
      allFormats: formats.toList()..sort(),
      allRooms: rooms.toList()..sort(),
      days: days,
      groupingAvailable: groupingAvailable,
      selected: (
        days: selectedDays,
        areas: _areas.intersection(areas),
        formats: _formats.intersection(formats),
        rooms: _rooms.intersection(rooms),
        showHourBars: _showHourBars,
      ),
    );
    final results = centered
        ? await showDialog<_ProgrammeSelection>(
            context: context,
            builder: (context) => Dialog(
              constraints: const BoxConstraints(maxWidth: 620),
              clipBehavior: Clip.antiAlias,
              child: filters(context),
            ),
          )
        : await showModalBottomSheet<_ProgrammeSelection>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            showDragHandle: true,
            backgroundColor: Theme.of(context).colorScheme.surface,
            builder: filters,
          );
    if (!mounted || results == null) return;
    setState(() {
      _selectedDays = results.days;
      _areas = results.areas;
      _formats = results.formats;
      _rooms = results.rooms;
      _showHourBars = results.showHourBars;
    });
  }

  DateTime _sessionDay(ProgrammeSession session) {
    final time = _startTime(session, widget.edition);
    return DateTime.utc(time.year, time.month, time.day);
  }
}

typedef _ProgrammeSelection = ({
  Set<DateTime> days,
  Set<String> areas,
  Set<String> formats,
  Set<String> rooms,
  bool showHourBars,
});

class _ProgrammePastBoundary extends StatelessWidget {
  const _ProgrammePastBoundary(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      key: const Key('programme-past-events-divider'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const Expanded(child: Divider()),
          Flexible(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
          const Expanded(child: Divider()),
        ],
      ),
    ),
  );
}

// Paint one sticky header inside each non-empty hour. Constraining it to
// its own block lets the next hour push it away, even in the reverse sliver
// above the live Past events boundary.
class _ProgrammeHourBlock extends StatelessWidget {
  const _ProgrammeHourBlock({
    required this.weekday,
    required this.hour,
    required this.background,
    required this.foreground,
    required this.rows,
  });

  final String weekday;
  final String hour;
  final Color background;
  final Color foreground;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.textScalerOf(context).scale(14) * 1.15 + 12)
        .clamp(32.0, double.infinity)
        .toDouble();
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Padding(
          padding: EdgeInsets.only(top: height),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          ),
        ),
        Positioned.fill(
          child: Flow(
            delegate: _ProgrammeHourPin(
              blockContext: context,
              position: Scrollable.of(context).position,
              height: height,
            ),
            children: [
              AbsorbPointer(
                child: Semantics(
                  header: true,
                  child: ColoredBox(
                    key: ValueKey('programme-hour-heading-$hour'),
                    color: background,
                    child: Center(
                      child: Text(
                        '$weekday · $hour',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: foreground,
                          fontFamily: StitchType.displayFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProgrammeHourPin extends FlowDelegate {
  _ProgrammeHourPin({
    required this.blockContext,
    required this.position,
    required this.height,
  }) : super(repaint: position);

  final BuildContext blockContext;
  final ScrollPosition position;
  final double height;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth, height: height);

  @override
  void paintChildren(FlowPaintingContext context) {
    final block = blockContext.findRenderObject();
    final Object? viewport = block == null
        ? null
        : RenderAbstractViewport.maybeOf(block);
    final viewportTop = block is RenderBox && viewport is RenderBox
        ? block.globalToLocal(viewport.localToGlobal(Offset.zero)).dy
        : 0.0;
    final limit = context.size.height - height;
    final top = viewportTop.clamp(0.0, limit).toDouble();
    context.paintChild(0, transform: Matrix4.translationValues(0, top, 0));
  }

  @override
  bool shouldRelayout(_ProgrammeHourPin oldDelegate) =>
      height != oldDelegate.height;

  @override
  bool shouldRepaint(_ProgrammeHourPin oldDelegate) => true;
}

OutlineInputBorder _programmeInputBorder(Color colour) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(10),
  borderSide: BorderSide(color: colour),
);

TextStyle _programmeMono(ThemeData theme) =>
    StitchType.mono(theme.textTheme.bodyMedium)
        .copyWith(color: theme.colorScheme.onSurfaceVariant);

class _ProgrammeSwitch extends StatelessWidget {
  const _ProgrammeSwitch({
    required this.allLabel,
    required this.savedLabel,
    required this.savedOnly,
    required this.onChanged,
  });

  final String allLabel;
  final String savedLabel;
  final bool savedOnly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget tab(String text, bool selected, bool value) => Expanded(
      child: ChoiceChip(
        label: SizedBox(
          width: double.infinity,
          child: Text(text, textAlign: TextAlign.center),
        ),
        labelPadding: const EdgeInsets.symmetric(horizontal: 8),
        showCheckmark: false,
        labelStyle: theme.textTheme.labelLarge?.copyWith(
          color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
        ),
        selected: selected,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        backgroundColor: Colors.transparent,
        selectedColor: scheme.brightness == Brightness.dark
            ? scheme.surfaceContainerLow
            : scheme.surfaceContainerLowest,
        side: BorderSide.none,
        padding: const EdgeInsets.symmetric(vertical: 8),
        onSelected: (_) => onChanged(value),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: scheme.surfaceContainerHigh,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            tab(allLabel, !savedOnly, false),
            tab(savedLabel, savedOnly, true),
          ],
        ),
      ),
    );
  }
}

class _ProgrammeDateChip extends StatelessWidget {
  const _ProgrammeDateChip({
    required this.label,
    required this.fullLabel,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String fullLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          backgroundColor: selected
              ? scheme.primaryContainer
              : scheme.surfaceContainerLowest,
          foregroundColor: selected
              ? scheme.onPrimaryContainer
              : scheme.onSurface,
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        onPressed: onTap,
        child: Semantics(
          label: fullLabel,
          excludeSemantics: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11),
              ),
              const SizedBox(height: 2),
              Icon(
                selected ? Icons.check_box : Icons.check_box_outline_blank,
                size: 15,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgrammeGroupTitle extends StatelessWidget {
  const _ProgrammeGroupTitle(this.title, {this.bold = false});

  final String title;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Semantics(
        header: true,
        child: Text(
          title.toUpperCase(),
          style: theme.textTheme.labelMedium?.copyWith(
            letterSpacing: 0.6,
            fontWeight: bold ? FontWeight.w700 : null,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

enum _ProgrammeTone { neutral, error, warning }

({Color fill, Color ink, Color outline}) _programmeWarning(ThemeData theme) {
  final dark = theme.brightness == Brightness.dark;
  final colourBlind =
      theme.extension<ConferenceAppearance>()?.colourBlind ?? false;
  return (
    fill: Color(
      dark
          ? (colourBlind ? 0xff6e3900 : 0xff763300)
          : (colourBlind ? 0xffffe8cc : 0xffffdbca),
    ),
    ink: Color(
      dark
          ? (colourBlind ? 0xffffe8cc : 0xffffdbca)
          : (colourBlind ? 0xff4a2500 : 0xff331200),
    ),
    outline: Color(
      dark
          ? (colourBlind ? 0xffffbb66 : 0xffffb68e)
          : (colourBlind ? 0xff944e00 : 0xff9b4500),
    ),
  );
}

class _ProgrammeCallout extends StatelessWidget {
  const _ProgrammeCallout({
    required this.title,
    required this.icon,
    this.body,
    this.action,
    this.tone = _ProgrammeTone.neutral,
  });

  final String title;
  final String? body;
  final IconData icon;
  final Widget? action;
  final _ProgrammeTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colours = switch (tone) {
      _ProgrammeTone.neutral => (
        fill: scheme.surfaceContainerLow,
        ink: scheme.onSurface,
        outline: scheme.outlineVariant,
      ),
      _ProgrammeTone.error => (
        fill: scheme.errorContainer,
        ink: scheme.onErrorContainer,
        outline: scheme.error,
      ),
      _ProgrammeTone.warning => _programmeWarning(theme),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colours.fill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colours.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: colours.ink),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colours.ink,
                          ),
                        ),
                      ),
                      if (body case final summary?) ...[
                        const SizedBox(height: 4),
                        Text(
                          summary,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colours.ink,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (action case final button?) ...[
              const SizedBox(height: 8),
              button,
            ],
          ],
        ),
      ),
    );
  }
}

class _ProgrammeSkeleton extends StatelessWidget {
  const _ProgrammeSkeleton();

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    final strings = AppLocalizations.of(context)!;
    Widget bar(double width, double height, Color colour) =>
        FractionallySizedBox(
          widthFactor: width,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: colour,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        );
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.loadingLiveProgramme,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            ExcludeSemantics(
              child: Column(
                children: [
                  for (var index = 0; index < 3; index++)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colours.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colours.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          bar(0.74, 16, colours.surfaceContainerHighest),
                          const SizedBox(height: 10),
                          bar(0.54, 12, colours.surfaceContainerHigh),
                          const SizedBox(height: 8),
                          bar(0.42, 12, colours.surfaceContainerHigh),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgrammeFilters extends StatefulWidget {
  const _ProgrammeFilters({
    super.key,
    required this.allAreas,
    required this.allFormats,
    required this.allRooms,
    required this.days,
    required this.groupingAvailable,
    required this.selected,
  });

  final List<String> allAreas;
  final List<String> allFormats;
  final List<String> allRooms;
  final List<DateTime> days;
  final bool groupingAvailable;
  final _ProgrammeSelection selected;

  @override
  State<_ProgrammeFilters> createState() => _ProgrammeFiltersState();
}

class _ProgrammeFiltersState extends State<_ProgrammeFilters> {
  late final _draftDays = {...widget.selected.days};
  late final _areas = {...widget.selected.areas};
  late final _formats = {...widget.selected.formats};
  late final _rooms = {...widget.selected.rooms};
  late bool _showHourBars = widget.selected.showHourBars;

  Future<void> _openRooms() => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _ProgrammeRoomPicker(
      allRooms: widget.allRooms,
      selected: _rooms,
      onChanged: (rooms) {
        if (!mounted) return;
        setState(() {
          _rooms
            ..clear()
            ..addAll(rooms);
        });
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colours = theme.colorScheme;

    Widget sectionHeading(String heading, int count, {bool bold = false}) =>
        Row(
          children: [
            Expanded(child: _ProgrammeGroupTitle(heading, bold: bold)),
            Text(
              count == 0
                  ? strings.programmeAllTab
                  : strings.programmeRoomsSelected(count),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colours.onSurfaceVariant,
              ),
            ),
          ],
        );

    Widget group(
      String heading,
      List<String> options,
      Set<String> selected, {
      bool areas = false,
    }) {
      Widget tile(String option) {
        final active = selected.contains(option);
        final ink = areas
            ? _areaInk(theme, option)
            : active
            ? colours.onPrimaryContainer
            : colours.onSurface;
        final fill = areas
            ? _areaTint(theme, option)
            : active
            ? colours.primaryContainer
            : colours.surfaceContainerLowest;
        final check = areas ? ink : colours.primary;
        final label = Text(option);
        final standardText = MediaQuery.textScalerOf(context).scale(12) <= 12;
        return Semantics(
          key: ValueKey('programme-${areas ? 'area' : 'format'}:$option'),
          selected: active,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              alignment: AlignmentDirectional.centerStart,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              foregroundColor: ink,
              backgroundColor: fill,
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              side: BorderSide(
                color: active ? check : colours.outlineVariant,
                width: active ? 2 : 1,
              ),
            ),
            onPressed: () => setState(() {
              if (!selected.add(option)) selected.remove(option);
            }),
            child: Row(
              children: [
                if (!areas) ...[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: _CompactFormatIcon(option),
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: standardText
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: label,
                        )
                      : label,
                ),
                const SizedBox(width: 2),
                SizedBox(
                  width: 14,
                  child: active
                      ? Icon(Icons.check_circle, size: 14, color: check)
                      : null,
                ),
              ],
            ),
          ),
        );
      }

      final stitchRows = areas
          ? const [
              ['recreational', 'operation', 'engineering'],
              ['navigation', 'research'],
            ]
          : const [
              ['presentation', 'conversation'],
              ['workshop', 'panel', 'larp', 'lab'],
              ['roomparty', 'miscellaneous'],
            ];
      final remaining = [...options];
      final rows = <(int, List<String>)>[];
      for (final (rowIndex, stitchRow) in stitchRows.indexed) {
        final row = <String>[];
        for (final key in stitchRow) {
          final index = remaining.indexWhere(
            (option) =>
                option.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '') == key,
          );
          if (index >= 0) row.add(remaining.removeAt(index));
        }
        if (row.isNotEmpty) {
          rows.add(((areas ? rowIndex == 0 : rowIndex == 1) ? 3 : 2, row));
        }
      }
      if (remaining.isNotEmpty) rows.add((2, remaining));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          sectionHeading(heading, selected.length, bold: true),
          for (final (index, (columns, row)) in rows.indexed) ...[
            if (index > 0) const SizedBox(height: 6),
            _ProgrammeFilterGrid(
              columns: columns,
              minimumWidth: columns == 3 ? 96 : 140,
              gap: 6,
              children: row.map(tile).toList(),
            ),
          ],
        ],
      );
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.filterProgramme,
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .closeButtonTooltip,
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Text(
                  strings.filterMatchNote,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colours.onSurfaceVariant,
                  ),
                ),
                if (widget.days.isNotEmpty) ...[
                  sectionHeading(strings.programmeFilterDay, _draftDays.length),
                  _ProgrammeFilterGrid(
                    key: const Key('programme-day-filter'),
                    columns: 5,
                    minimumWidth: 53,
                    children: [
                      for (final day in [null, ...widget.days])
                        _ProgrammeDateChip(
                          label: day == null
                              ? strings.programmeAllTab
                              : DateFormat.E(strings.localeName)
                                    .format(day)
                                    .replaceFirst(RegExp(r'\.$'), '')
                                    .toUpperCase(),
                          fullLabel: day == null
                              ? strings.programmeFilterAllDays
                              : DateFormat.EEEE(strings.localeName).format(day),
                          selected: day == null
                              ? _draftDays.isEmpty
                              : _draftDays.contains(day),
                          onTap: () => setState(() {
                            if (day == null) {
                              _draftDays.clear();
                            } else if (!_draftDays.add(day)) {
                              _draftDays.remove(day);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
                if (widget.allAreas.isNotEmpty)
                  group(
                    strings.filterAreas,
                    widget.allAreas,
                    _areas,
                    areas: true,
                  ),
                if (widget.allFormats.isNotEmpty)
                  group(strings.filterFormats, widget.allFormats, _formats),
                if (widget.allRooms.isNotEmpty) ...[
                  _ProgrammeGroupTitle(strings.programmeFilterRooms),
                  Card.outlined(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      key: const Key('programme-rooms-picker'),
                      leading: const Icon(Icons.meeting_room_outlined),
                      title: Text(
                        _rooms.isEmpty
                            ? strings.programmeNoRoomSelection
                            : strings.programmeRoomsSelected(_rooms.length),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _openRooms,
                    ),
                  ),
                ],
                if (widget.groupingAvailable) ...[
                  _ProgrammeGroupTitle(strings.programmeDisplayOptions),
                  Card.outlined(
                    margin: EdgeInsets.zero,
                    child: SwitchListTile(
                      key: const Key('programme-hour-grouping'),
                      title: Text(strings.programmeShowHourSeparators),
                      value: _showHourBars,
                      onChanged: (value) =>
                          setState(() => _showHourBars = value),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              children: [
                OutlinedButton(
                  onPressed: () => setState(() {
                    _draftDays.clear();
                    _areas.clear();
                    _formats.clear();
                    _rooms.clear();
                  }),
                  child: Text(strings.clearProgrammeFilters),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, (
                    days: {..._draftDays},
                    areas: {..._areas},
                    formats: {..._formats},
                    rooms: {..._rooms},
                    showHourBars: _showHourBars,
                  )),
                  child: Text(strings.applyProgrammeFilters),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgrammeFilterGrid extends StatelessWidget {
  const _ProgrammeFilterGrid({
    super.key,
    required this.columns,
    required this.minimumWidth,
    required this.children,
    this.gap = 4,
  });

  final int columns;
  final double minimumWidth;
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
      final count =
          ((constraints.maxWidth + gap) / (minimumWidth * scale + gap))
              .floor()
              .clamp(1, columns);
      final width = (constraints.maxWidth - gap * (count - 1)) / count;
      return Wrap(
        spacing: gap,
        runSpacing: 4,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class _ProgrammeRoomPicker extends StatefulWidget {
  const _ProgrammeRoomPicker({
    required this.allRooms,
    required this.selected,
    required this.onChanged,
  });

  final List<String> allRooms;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  State<_ProgrammeRoomPicker> createState() => _ProgrammeRoomPickerState();
}

class _ProgrammeRoomPickerState extends State<_ProgrammeRoomPicker> {
  late final _selected = {...widget.selected};
  String _query = '';

  void _updateSelection(VoidCallback update) {
    setState(update);
    widget.onChanged(_selected);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final insets = MediaQuery.viewInsetsOf(context);
    final rooms = widget.allRooms
        .where((room) => room.toLowerCase().contains(_query))
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: insets.bottom),
      child: FractionallySizedBox(
        heightFactor: .9,
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: material.backButtonTooltip,
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back),
                    ),
                    Expanded(
                      child: Text(
                        strings.programmeFilterRooms,
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  key: const Key('programme-room-search'),
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: strings.programmeRoomSearch,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(strings.programmeRoomsSelected(_selected.length)),
              ),
              Expanded(
                child: rooms.isEmpty
                    ? Center(child: Text(strings.programmeRoomNoResults))
                    : ListView.builder(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: rooms.length,
                        itemBuilder: (context, index) {
                          final room = rooms[index];
                          return CheckboxListTile(
                            key: ValueKey('programme-room:$room'),
                            title: Text(room),
                            value: _selected.contains(room),
                            onChanged: (enabled) => _updateSelection(() {
                              if (enabled == true) {
                                _selected.add(room);
                              } else {
                                _selected.remove(room);
                              }
                            }),
                          );
                        },
                      ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    OutlinedButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => _updateSelection(_selected.clear),
                      child: Text(strings.programmeClearRooms),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(strings.programmeRoomDone),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _TimetableSlot = ({Activity activity, ProgrammeSession session});

class _ProgrammeViewBand extends StatelessWidget {
  const _ProgrammeViewBand(this.label, {required this.brand});

  final String label;
  final ConferenceBrand brand;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: ColoredBox(
      color: brand.blue,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(
          label,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: brand.white),
        ),
      ),
    ),
  );
}

class _RoomTimetable extends StatelessWidget {
  const _RoomTimetable({
    super.key,
    required this.sessions,
    required this.edition,
    required this.controller,
  });

  final List<_TimetableSlot> sessions;
  final ConferenceEdition edition;
  final ProgrammeController controller;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final date = DateFormat('EEEE d MMM', strings.localeName);
    final byRoom = <String, List<_TimetableSlot>>{};
    final byTime = <DateTime, Map<String, List<_TimetableSlot>>>{};
    for (final slot in sessions) {
      final room = slot.session.location.trim();
      byRoom.putIfAbsent(room, () => []).add(slot);
      byTime
          .putIfAbsent(_startTime(slot.session, edition), () => {})
          .putIfAbsent(room, () => [])
          .add(slot);
    }
    final rooms = byRoom.keys.toList()
      ..sort(
        (a, b) => a.isEmpty
            ? (b.isEmpty ? 0 : 1)
            : b.isEmpty
            ? -1
            : a.toLowerCase().compareTo(b.toLowerCase()),
      );
    final day = date.format(_startTime(sessions.first.session, edition));
    return LayoutBuilder(
      builder: (context, size) {
        final compare =
            rooms.length > 1 &&
            (size.maxWidth >= 640 ||
                (size.maxWidth >= 560 &&
                    MediaQuery.orientationOf(context) ==
                        Orientation.landscape)) &&
            MediaQuery.textScalerOf(context).scale(14) <= 19;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ProgrammeViewBand(
              strings.timetableDate(day),
              brand: edition.brand,
            ),
            const SizedBox(height: 8),
            if (compare)
              _TimetableGrid(
                rooms: rooms,
                byTime: byTime,
                edition: edition,
                controller: controller,
                day: day,
                availableWidth: size.maxWidth,
              )
            else
              for (final entry in byTime.entries) ...[
                _TimetableRoomName(
                  DateFormat.Hm(strings.localeName).format(entry.key),
                ),
                for (final room in rooms)
                  for (final slot
                      in entry.value[room] ?? const <_TimetableSlot>[])
                    _TimetableActivity(
                      slot: slot,
                      edition: edition,
                      controller: controller,
                      day: day,
                      showRoom: true,
                    ),
              ],
          ],
        );
      },
    );
  }
}

class _TimetableRoomName extends StatelessWidget {
  const _TimetableRoomName(this.label, {this.maxLines});
  final String label;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Text(
        label,
        semanticsLabel: label,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleSmall,
      ),
    ),
  );
}

class _TimetableGrid extends StatefulWidget {
  const _TimetableGrid({
    required this.rooms,
    required this.byTime,
    required this.edition,
    required this.controller,
    required this.day,
    required this.availableWidth,
  });

  final List<String> rooms;
  final Map<DateTime, Map<String, List<_TimetableSlot>>> byTime;
  final ConferenceEdition edition;
  final ProgrammeController controller;
  final String day;
  final double availableWidth;

  @override
  State<_TimetableGrid> createState() => _TimetableGridState();
}

class _TimetableGridState extends State<_TimetableGrid> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final time = DateFormat.Hm(strings.localeName);
    const timeWidth = 72.0;
    const spacing = 12.0;
    const minRoomWidth = 184.0;
    final roomSpace =
        widget.availableWidth - timeWidth - widget.rooms.length * spacing;
    final roomWidth = (roomSpace / widget.rooms.length)
        .clamp(minRoomWidth, 340.0)
        .toDouble();
    final overflow = roomSpace < widget.rooms.length * minRoomWidth;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (overflow) ...[
          Text(
            strings.timetableHint,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Scrollbar(
          controller: _scroll,
          thumbVisibility: overflow,
          trackVisibility: overflow,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: SingleChildScrollView(
              key: const Key('programme-timetable-horizontal-scroll'),
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.only(bottom: overflow ? 12 : 0),
              child: DataTable(
                horizontalMargin: 0,
                columnSpacing: spacing,
                dividerThickness: 0,
                headingRowHeight: 55,
                dataRowMinHeight: 64,
                dataRowMaxHeight: double.infinity,
                columns: [
                  DataColumn(
                    label: SizedBox(
                      width: timeWidth,
                      child: _TimetableRoomName(
                        strings.timetableStarts,
                        maxLines: 2,
                      ),
                    ),
                  ),
                  for (final room in widget.rooms)
                    DataColumn(
                      label: SizedBox(
                        width: roomWidth,
                        child: _TimetableRoomName(
                          room.isEmpty ? strings.unpublishedRoom : room,
                          maxLines: 2,
                        ),
                      ),
                    ),
                ],
                rows: [
                  for (final entry in widget.byTime.entries)
                    DataRow(
                      cells: [
                        DataCell(
                          Text(
                            time.format(entry.key),
                            style: _programmeMono(theme),
                          ),
                        ),
                        for (final room in widget.rooms)
                          DataCell(
                            SizedBox(
                              width: roomWidth,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (final slot
                                        in entry.value[room] ??
                                            const <_TimetableSlot>[])
                                      _TimetableActivity(
                                        slot: slot,
                                        edition: widget.edition,
                                        controller: widget.controller,
                                        day: widget.day,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimetableActivity extends StatelessWidget {
  const _TimetableActivity({
    required this.slot,
    required this.edition,
    required this.controller,
    required this.day,
    this.showRoom = false,
  });

  final _TimetableSlot slot;
  final ConferenceEdition edition;
  final ProgrammeController controller;
  final String day;
  final bool showRoom;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    final saved = controller.isSaved(slot.activity);
    final fill = _programmeRowFill(theme, slot.activity);
    final colourBlind =
        theme.extension<ConferenceAppearance>()?.colourBlind ?? false;
    final ink = fill != null ? edition.brand.navy : colours.onSurface;
    final time = slot.session.end.isAfter(slot.session.start)
        ? _programmeTimeRange(slot.session, edition, strings.localeName)
        : DateFormat.Hm(strings.localeName)
              .format(_startTime(slot.session, edition));
    final room = slot.session.location.trim();
    final location = room.isEmpty ? strings.unpublishedRoom : room;
    final format = _formatLabel(slot.activity);
    final area = _areaLabel(slot.activity);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(9),
      side: BorderSide(color: saved ? colours.primary : colours.outlineVariant),
    );
    void open() =>
        openActivityDetails(context, slot.activity, edition, controller);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        key: const ValueKey('timetable-programme-cell-surface'),
        color: fill ?? colours.surfaceContainerLowest,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          label: [
            slot.activity.title,
            day,
            time,
            location,
            if (format.isNotEmpty) format,
            if (area.isNotEmpty) area,
          ].join(', '),
          onTap: open,
          excludeSemantics: true,
          child: InkWell(
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          slot.activity.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: ink,
                          ),
                        ),
                      ),
                      if (saved) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.star_rounded, size: 15, color: ink),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Text(
                        time,
                        style: _programmeMono(theme).copyWith(color: ink),
                      ),
                      if (showRoom)
                        Text(
                          location,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: ink,
                          ),
                        ),
                      if (format.isNotEmpty)
                        _ProgrammeTag(
                          format,
                          icon: _CompactFormatIcon(
                            slot.activity.programmeItem.format.slug ?? format,
                          ),
                          border: colours.outline,
                        ),
                    ],
                  ),
                  if ((colourBlind || fill == null) && area.isNotEmpty)
                    Text(
                      area,
                      style: theme.textTheme.bodySmall?.copyWith(color: ink),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Color? _officialAreaTint(ThemeData theme, String value) {
  final appearance = theme.extension<ConferenceAppearance>();
  if (appearance == null || appearance.colourBlind) return null;
  return appearance.brand.areaTints[value.trim().toLowerCase()];
}

Color _areaTint(ThemeData theme, String value) =>
    _officialAreaTint(theme, value) ?? theme.colorScheme.surfaceContainerHigh;

Color _areaInk(ThemeData theme, String value) =>
    _officialAreaTint(theme, value) == null
    ? theme.colorScheme.onSurface
    : theme.extension<ConferenceAppearance>()!.brand.navy;

class _ProgrammeLanguageNote extends StatelessWidget {
  const _ProgrammeLanguageNote(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(
            Icons.language,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgrammeRating extends StatelessWidget {
  const _ProgrammeRating(this.score, {this.interaction = false});

  final int score;
  final bool interaction;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final label = interaction
        ? strings.interaction(score)
        : strings.complexity(score);
    final name = interaction
        ? strings.programmeInteractionLabel
        : strings.programmeComplexityLabel;
    final help = interaction
        ? [
            strings.programmeInteractionHelp,
            strings.programmeInteractionLow,
            strings.programmeInteractionHigh,
          ]
        : [
            strings.programmeComplexityHelp,
            strings.programmeComplexityLow,
            strings.programmeComplexityHigh,
          ];

    return OutlinedButton(
      key: ValueKey(
        interaction
            ? 'programme-interaction-help'
            : 'programme-complexity-help',
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        foregroundColor: theme.colorScheme.onSurface,
        backgroundColor: theme.colorScheme.surfaceContainerLow,
        side: BorderSide(color: theme.colorScheme.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(name),
          constraints: const BoxConstraints(maxWidth: 440),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(help[0]),
              const SizedBox(height: 12),
              Text(help[1]),
              const SizedBox(height: 6),
              Text(help[2]),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(MaterialLocalizations.of(context).closeButtonLabel),
            ),
          ],
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            interaction ? Icons.people_outline : Icons.signal_cellular_alt,
            size: 16,
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(label)),
          const SizedBox(width: 6),
          Icon(
            Icons.info_outline,
            size: 15,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _ProgrammeDetailMetadata extends StatelessWidget {
  const _ProgrammeDetailMetadata(this.activity);

  final Activity activity;

  @override
  Widget build(BuildContext context) {
    final format = _formatLabel(activity);
    final area = _areaLabel(activity);
    final ratings = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (activity.programmeItem.complexity case final score?)
          _ProgrammeRating(score),
        if (activity.programmeItem.interaction case final score?)
          _ProgrammeRating(score, interaction: true),
      ],
    );
    final tags = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        if (format.isNotEmpty)
          _ProgrammeTag(
            format,
            minHeight: 24,
            icon: SizedBox.square(
              dimension: 16,
              child: FittedBox(
                child: _FormatIcon(
                  activity.programmeItem.format.slug ?? format,
                ),
              ),
            ),
          ),
        if (area.isNotEmpty) _AreaTag(activity, minHeight: 24),
      ],
    );
    if (ratings.children.isEmpty) {
      return Align(alignment: AlignmentDirectional.centerEnd, child: tags);
    }
    if (tags.children.isEmpty) return ratings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [ratings, const SizedBox(height: 8), tags],
    );
  }
}

class _CompactFormatIcon extends StatelessWidget {
  const _CompactFormatIcon(this.format);
  final String format;

  @override
  Widget build(BuildContext context) {
    final key = format.trim().toLowerCase().replaceAll(' ', '-');
    final ink = Theme.of(context).colorScheme.onSurfaceVariant;
    return ExcludeSemantics(
      child: key == 'miscellaneous'
          ? _MiscellaneousGlyph(size: 16, ink: ink)
          : Icon(
              switch (key) {
                'presentation' => Icons.co_present_outlined,
                'panel' => Icons.groups_outlined,
                'conversation' => Icons.forum_outlined,
                'workshop' => Icons.handyman_outlined,
                'larp' => Icons.theater_comedy_outlined,
                'room-party' => Icons.celebration_outlined,
                _ => Icons.event_note_outlined,
              },
              size: 16,
              color: ink,
            ),
    );
  }
}

class _MiscellaneousGlyph extends StatelessWidget {
  const _MiscellaneousGlyph({required this.size, this.ink});

  final double size;
  final Color? ink;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/programme/miscellaneous.svg',
    key: const ValueKey('miscellaneous-format-glyph'),
    width: size,
    height: size,
    colorFilter: ink == null ? null : ColorFilter.mode(ink!, BlendMode.srcIn),
  );
}

class _FormatIcon extends StatelessWidget {
  const _FormatIcon(this.format);
  final String format;

  @override
  Widget build(BuildContext context) {
    final key = format.trim().toLowerCase().replaceAll(' ', '-');
    const png = {'presentation', 'conversation', 'workshop', 'larp'};
    const svg = {'panel', 'room-party', 'miscellaneous'};
    if (!png.contains(key) && !svg.contains(key)) {
      return const ExcludeSemantics(
        child: Icon(Icons.event_note_outlined, size: 15),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: switch (key) {
          'miscellaneous' => const _MiscellaneousGlyph(size: 18),
          _ when svg.contains(key) => SvgPicture.asset(
            'assets/programme/$key.svg',
            width: 18,
            height: 18,
          ),
          _ => Image.asset('assets/programme/$key.png', width: 18, height: 18),
        },
      ),
    );
  }
}

class _AreaTag extends StatelessWidget {
  const _AreaTag(this.activity, {this.minHeight = 0});

  final Activity activity;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final area = activity.programmeItem.area;
    final key = _officialAreaTint(theme, area.slug ?? '') != null
        ? area.slug!
        : area.name;
    return _ProgrammeTag(
      area.name,
      ink: _areaInk(theme, key),
      fill: _areaTint(theme, key),
      minHeight: minHeight,
    );
  }
}

class _ProgrammeTag extends StatelessWidget {
  const _ProgrammeTag(
    this.label, {
    this.fill,
    this.ink,
    this.icon,
    this.border,
    this.minHeight = 0,
  });
  final String label;
  final Color? fill;
  final Color? ink;
  final Widget? icon;
  final Color? border;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill ?? theme.colorScheme.surfaceContainerHigh,
          border: border == null ? null : Border.all(color: border!),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[icon!, const SizedBox(width: 4)],
              Flexible(
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: ink ?? theme.colorScheme.onSurface,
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

/// The compact session row shared by Programme and the live Today agenda.
class ProgrammeActivityRow extends StatelessWidget {
  const ProgrammeActivityRow({
    super.key,
    required this.activity,
    required this.edition,
    required this.controller,
    required this.session,
    required this.visibleSessionCount,
    required this.showConflict,
    this.showEndTime = false,
    this.chronological = false,
    this.roomGrouped = false,
    this.elapsedFraction,
    this.contentPadding = EdgeInsets.zero,
  });

  final Activity activity;
  final ConferenceEdition edition;
  final ProgrammeController controller;
  final ProgrammeSession? session;
  final int visibleSessionCount;
  final bool showConflict;
  final bool showEndTime;
  final bool chronological;
  final bool roomGrouped;
  bool get usesAreaColourRow => chronological || roomGrouped;
  final double? elapsedFraction;
  final EdgeInsetsGeometry contentPadding;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = strings.localeName;
    final saved = controller.isSaved(activity);
    final current = session;
    final format = _formatLabel(activity);
    final area = _areaLabel(activity);
    final colourBlind =
        theme.extension<ConferenceAppearance>()?.colourBlind ?? false;
    final formatIcon = _CompactFormatIcon(
      activity.programmeItem.format.slug?.trim().isNotEmpty == true
          ? activity.programmeItem.format.slug!
          : format,
    );
    final clock = DateFormat.Hm(locale);
    final start = current == null
        ? null
        : clock.format(
            showEndTime
                ? edition.eventTime(current.start)
                : _startTime(current, edition),
          );
    final end = current == null
        ? null
        : usesAreaColourRow
        ? (current.end.isAfter(current.start)
              ? clock.format(current.localEnd ?? edition.eventTime(current.end))
              : null)
        : showEndTime
        ? clock.format(edition.eventTime(current.end))
        : null;
    final rowFill = usesAreaColourRow
        ? _programmeRowFill(theme, activity)
        : null;
    final rowInk = rowFill == null ? null : edition.brand.navy;
    final elapsed = elapsedFraction?.clamp(0.0, 1.0).toDouble();
    final progressLabel = elapsed == null
        ? null
        : strings.todaySessionProgress((elapsed * 100).floor());
    final location = current?.location.trim() ?? '';
    final textScale = MediaQuery.textScalerOf(context);
    final largeText = textScale.scale(14) >= 21;
    final timeStyle = _programmeMono(theme);
    final timeWidth = (textScale.scale(timeStyle.fontSize ?? 14) * 3.2 + 8)
        .clamp(53.0, 116.0)
        .toDouble();
    final metadata = [
      if (roomGrouped && current != null)
        DateFormat.EEEE(locale).format(_startTime(current, edition))
      else if (location.isNotEmpty)
        location,
      ?progressLabel,
      if (current == null && controller.schedulePublished != false)
        strings.unscheduledActivity,
      if (visibleSessionCount > 1)
        strings.programmeSessionCount(visibleSessionCount),
    ].join(' · ');
    final metadataText = Text(
      metadata,
      maxLines: largeText || progressLabel != null ? null : 1,
      overflow: largeText || progressLabel != null
          ? null
          : TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    );
    final areaTag = Align(
      alignment: AlignmentDirectional.centerEnd,
      widthFactor: 1,
      child: _AreaTag(activity),
    );
    final row = Column(
      children: [
        Padding(
          padding: contentPadding,
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => openActivityDetails(
                    context,
                    activity,
                    edition,
                    controller,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: usesAreaColourRow ? 4 : 6,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (usesAreaColourRow) {
                            return _ChronologicalActivityContent(
                              title: activity.title,
                              area: area,
                              showArea: colourBlind || rowFill == null,
                              format: format,
                              formatIcon: formatIcon,
                              metadata: metadata,
                              roomForSemantics: roomGrouped && current != null
                                  ? (location.isEmpty
                                        ? strings.unpublishedRoom
                                        : location)
                                  : null,
                              start: start,
                              end: end,
                              timeWidth: timeWidth,
                              largeText: largeText,
                              ink: rowInk,
                            );
                          }
                          final showFormatBadge =
                              colourBlind && format.isNotEmpty;
                          final formatFitsUnderTime =
                              showFormatBadge &&
                              constraints.maxWidth >= 304 &&
                              textScale.scale(14) <= 16;
                          final formatBadge = _ProgrammeTag(
                            format,
                            icon: formatIcon,
                            border: scheme.outline,
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: formatFitsUnderTime
                                        ? 126
                                        : timeWidth,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        if (end == null)
                                          Text(start ?? '—', style: timeStyle)
                                        else
                                          Semantics(
                                            label: '$start–$end',
                                            excludeSemantics: true,
                                            child: Column(
                                              children: [
                                                Text(start!, style: timeStyle),
                                                Text(
                                                  '–$end',
                                                  style: timeStyle.copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        if (format.isNotEmpty &&
                                            !colourBlind) ...[
                                          const SizedBox(height: 3),
                                          Tooltip(
                                            message: format,
                                            child: formatIcon,
                                          ),
                                        ],
                                        if (formatFitsUnderTime) ...[
                                          const SizedBox(height: 3),
                                          formatBadge,
                                        ],
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          activity.title,
                                          semanticsLabel: activity.title,
                                          maxLines: largeText ? null : 1,
                                          overflow: largeText
                                              ? null
                                              : TextOverflow.ellipsis,
                                          style: theme.textTheme.titleSmall,
                                        ),
                                        if (area.isEmpty) ...[
                                          if (metadata.isNotEmpty) metadataText,
                                        ] else
                                          LayoutBuilder(
                                            builder: (context, constraints) {
                                              if (largeText ||
                                                  constraints.maxWidth < 180) {
                                                return Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    if (metadata.isNotEmpty)
                                                      metadataText,
                                                    areaTag,
                                                  ],
                                                );
                                              }
                                              return Row(
                                                children: [
                                                  Expanded(child: metadataText),
                                                  const SizedBox(width: 6),
                                                  ConstrainedBox(
                                                    constraints: BoxConstraints(
                                                      maxWidth:
                                                          constraints.maxWidth *
                                                          .6,
                                                    ),
                                                    child: areaTag,
                                                  ),
                                                ],
                                              );
                                            },
                                          ),
                                        if (showConflict)
                                          Text(
                                            strings.overlap,
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: _programmeWarning(
                                                    theme,
                                                  ).outline,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (showFormatBadge && !formatFitsUnderTime)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 6,
                                    top: 3,
                                  ),
                                  child: formatBadge,
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('save-${activity.id}'),
                tooltip: saved
                    ? strings.removeSession(activity.title)
                    : strings.saveSession(activity.title),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(48),
                  foregroundColor:
                      rowInk ??
                      (saved ? scheme.primary : scheme.onSurfaceVariant),
                ),

                isSelected: saved,
                onPressed: controller.saving
                    ? null
                    : () => _toggleSaved(context, controller, activity),
                icon: const Icon(Icons.star_border_rounded),
                selectedIcon: const Icon(Icons.star_rounded),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
    if (usesAreaColourRow) {
      return Material(
        key: ValueKey(
          roomGrouped
              ? 'room-programme-row-surface'
              : 'chronological-programme-row-surface',
        ),
        color: rowFill ?? Colors.transparent,
        child: row,
      );
    }
    if (elapsed == null || elapsed == 0) return row;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: elapsed,
              child: DecoratedBox(
                key: const Key('today-session-progress-fill'),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(
                    alpha: theme.brightness == Brightness.dark ? .13 : .07,
                  ),
                  border: BorderDirectional(
                    end: BorderSide(
                      color: scheme.primary.withValues(
                        alpha: colourBlind ? .92 : .55,
                      ),
                      width: colourBlind ? 2 : 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        row,
      ],
    );
  }
}

Color? _programmeRowFill(ThemeData theme, Activity activity) {
  final palette = theme.extension<ConferenceAppearance>()?.brand.areaTints;
  final area = activity.programmeItem.area;
  return palette?[area.slug?.trim().toLowerCase()] ??
      palette?[area.name.trim().toLowerCase()];
}

class _ChronologicalActivityContent extends StatelessWidget {
  const _ChronologicalActivityContent({
    required this.title,
    required this.area,
    required this.showArea,
    required this.format,
    required this.formatIcon,
    required this.metadata,
    this.roomForSemantics,
    required this.start,
    required this.end,
    required this.timeWidth,
    required this.largeText,
    required this.ink,
  });

  final String title;
  final String area;
  final bool showArea;
  final String format;
  final Widget formatIcon;
  final String metadata;
  final String? roomForSemantics;
  final String? start;
  final String? end;
  final double timeWidth;
  final bool largeText;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final secondary = ink ?? scheme.onSurfaceVariant;
    final titleStyle = theme.textTheme.titleSmall?.copyWith(color: ink);
    final detailStyle = theme.textTheme.bodySmall?.copyWith(color: secondary);
    final timeStyle = _programmeMono(theme).copyWith(color: ink, height: 1.15);

    Widget timeCell(String? value, TextStyle style) => SizedBox(
      width: timeWidth,
      child: value == null
          ? null
          : Text(value, textAlign: TextAlign.start, style: style),
    );

    return Semantics(
      label: roomForSemantics == null
          ? (!showArea && area.isNotEmpty ? area : null)
          : [
              roomForSemantics!,
              if (!showArea && area.isNotEmpty) area,
            ].join(', '),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final badgeWidth = ((constraints.maxWidth - timeWidth) * .63)
              .clamp(36.0, largeText ? 210.0 : 150.0)
              .toDouble();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  timeCell(start ?? '-', timeStyle),
                  Expanded(
                    child: Text(
                      title,
                      semanticsLabel: title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle,
                    ),
                  ),
                ],
              ),
              if (end != null || metadata.isNotEmpty || format.isNotEmpty)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    timeCell(end, timeStyle.copyWith(color: secondary)),
                    Expanded(
                      child: Text(
                        metadata,
                        maxLines: largeText ? null : 1,
                        overflow: largeText ? null : TextOverflow.ellipsis,
                        style: detailStyle,
                      ),
                    ),
                    if (format.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: badgeWidth),
                        child: _ProgrammeTag(
                          format,
                          icon: formatIcon,
                          border: scheme.outline,
                        ),
                      ),
                    ],
                  ],
                ),
              if (showArea && area.isNotEmpty)
                Padding(
                  padding: EdgeInsetsDirectional.only(start: timeWidth),
                  child: Text(area, style: detailStyle),
                ),
            ],
          );
        },
      ),
    );
  }
}

class EventBadge extends StatelessWidget {
  const EventBadge({super.key, required this.edition});

  final ConferenceEdition edition;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colourBlind =
        theme.extension<ConferenceAppearance>()?.colourBlind ?? false;
    final scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (colourBlind) ...[
              ExcludeSemantics(
                child: Icon(
                  Icons.rocket_launch_outlined,
                  size: 15,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                strings.knudepunkt,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityDetails extends StatelessWidget {
  const _ActivityDetails({
    required this.activity,
    required this.edition,
    required this.controller,
  });

  final Activity activity;
  final ConferenceEdition edition;
  final ProgrammeController controller;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildAtWidth(context, constraints.maxWidth),
  );

  Widget _buildAtWidth(BuildContext context, double width) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    final date = DateFormat('EEE d MMM', strings.localeName);
    final locations = activity.sessions;
    final canExport =
        activity.programmeItem.approved &&
        controller.schedulePublished != false;
    final compact =
        width < 440 || MediaQuery.textScalerOf(context).scale(14) > 18;
    return Scaffold(
      backgroundColor: colours.surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: colours.surfaceContainer,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(strings.programme),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, child) {
                final saved = controller.isSaved(activity);
                final label = saved
                    ? strings.removeSavedActivity
                    : strings.saveActivity;
                final icon = Icon(
                  saved ? Icons.star_rounded : Icons.star_border_rounded,
                );
                void toggle() => _toggleSaved(context, controller, activity);
                final foreground = saved
                    ? colours.onPrimaryContainer
                    : colours.onSurface;
                final background = saved
                    ? colours.primaryContainer
                    : colours.surfaceContainerLowest;
                // Preserve visible text where it comfortably fits. Long
                // translations and larger text use the same labelled icon.
                final labelPainter = TextPainter(
                  text: TextSpan(
                    text: label,
                    style: theme.textTheme.labelLarge,
                  ),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout();
                final iconOnly =
                    compact || labelPainter.width + 76 > width * .55;
                labelPainter.dispose();
                return Semantics(
                  toggled: saved,
                  child: iconOnly
                      ? IconButton(
                          tooltip: label,
                          icon: icon,
                          style: IconButton.styleFrom(
                            backgroundColor: background,
                            foregroundColor: foreground,
                          ),
                          onPressed: controller.saving ? null : toggle,
                        )
                      : OutlinedButton.icon(
                          icon: icon,
                          label: Text(label),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            backgroundColor: background,
                            foregroundColor: foreground,
                            side: BorderSide(
                              color: saved
                                  ? colours.primary
                                  : colours.outlineVariant,
                            ),
                          ),
                          onPressed: controller.saving ? null : toggle,
                        ),
                );
              },
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
              children: [
                _ProgrammeDetailPanel(
                  key: const Key('programme-detail-hero'),
                  fill: colours.surfaceContainerHigh,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        activity.title,
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _ProgrammeDetailMetadata(activity),
                  ],
                ),
                if (strings.localeName != 'en')
                  _ProgrammeLanguageNote(strings.programmeEnglishNotice),
                const SizedBox(height: 16),
                if (locations.isEmpty)
                  _ProgrammeCallout(
                    title: controller.schedulePublished == false
                        ? strings.scheduleNotPublished
                        : strings.unscheduledActivity,
                    body: strings.programmeUnscheduledDetail,
                    icon: Icons.schedule_outlined,
                  )
                else ...[
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      _DetailHeading(strings.publishedProgrammeSessions),
                      Text(
                        strings.conventionTime,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colours.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colours.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colours.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, session) in locations.indexed) ...[
                          if (index > 0) const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  [
                                    date.format(_startTime(session, edition)),
                                    session.end.isAfter(session.start)
                                        ? _programmeTimeRange(
                                            session,
                                            edition,
                                            strings.localeName,
                                          )
                                        : DateFormat.Hm(strings.localeName)
                                              .format(
                                                _startTime(session, edition),
                                              ),
                                  ].join(' · '),
                                  style: theme.textTheme.titleMedium,
                                ),
                                if (session.location.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    session.location,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colours.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                                if (canExport && canExportSession(session)) ...[
                                  const SizedBox(height: 8),
                                  CalendarExportButton(
                                    activity: activity,
                                    session: session,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (canExport && calendarEvents([activity]).length > 1)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: CalendarProgrammeTile(
                          activities: [activity],
                          sessionGroup: true,
                        ),
                      ),
                    ),
                ],
                if (activity.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _ProgrammeDetailPanel(
                    key: const Key('programme-detail-description'),
                    fill: colours.surfaceContainer,
                    children: [
                      _DetailHeading(strings.aboutProgrammeActivity),
                      const SizedBox(height: 8),
                      Text(
                        activity.description,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgrammeDetailPanel extends StatelessWidget {
  const _ProgrammeDetailPanel({
    super.key,
    required this.fill,
    required this.children,
  });

  final Color fill;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _DetailHeading extends StatelessWidget {
  const _DetailHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

String _programmeTimeRange(
  ProgrammeSession session,
  ConferenceEdition edition,
  String locale,
) {
  final time = DateFormat.Hm(locale);
  final endsAt = session.localEnd ?? edition.eventTime(session.end);
  return '${time.format(_startTime(session, edition))}–${time.format(endsAt)}';
}

DateTime _startTime(ProgrammeSession session, ConferenceEdition edition) =>
    session.localStart ?? edition.eventTime(session.start);

String _formatLabel(Activity activity) => activity.programmeItem.format.name;

String _areaLabel(Activity activity) => activity.programmeItem.area.name;

void openActivityDetails(
  BuildContext context,
  Activity activity,
  ConferenceEdition edition,
  ProgrammeController controller,
) {
  Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (context) => _ActivityDetails(
        activity: activity,
        edition: edition,
        controller: controller,
      ),
    ),
  );
}

Future<void> _toggleSaved(
  BuildContext context,
  ProgrammeController controller,
  Activity activity,
) async {
  try {
    await controller.toggle(activity);
  } catch (_) {
    if (!context.mounted) return;
    final strings = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.saveError)));
  }
}
