import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../backend/api_models.dart';
import 'programme.dart';

class ProgrammeScreen extends StatefulWidget {
  const ProgrammeScreen({
    super.key,
    required this.edition,
    required this.controller,
    required this.savedOnly,
    required this.onViewChanged,
  });

  final ConferenceEdition edition;
  final ProgrammeController controller;
  final bool savedOnly;
  final ValueChanged<bool> onViewChanged;

  @override
  State<ProgrammeScreen> createState() => _ProgrammeScreenState();
}

enum _ProgrammeLayout { list, rooms, timetable }

class _ProgrammeScreenState extends State<ProgrammeScreen> {
  DateTime? _day;
  Set<String> _formats = {};
  Set<String> _areas = {};
  Set<String> _rooms = {};
  final _search = TextEditingController();
  String _query = '';
  _ProgrammeLayout _layout = _ProgrammeLayout.list;

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _day = null;
      _formats.clear();
      _areas.clear();
      _rooms.clear();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: _buildProgramme,
  );

  Widget _buildProgramme(BuildContext context, Widget? child) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final controller = widget.controller;
    final savedOnly = widget.savedOnly;
    final live = controller.isLive;
    final scoped = controller.activities;
    final saved = scoped.where(controller.isSaved).toList();
    final dates = DateFormat('EEE d MMM', strings.localeName);
    final days =
        scoped.expand((item) => item.sessions.map(_sessionDay)).toSet().toList()
          ..sort();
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
    final count =
        selectedFormats.length + selectedAreas.length + selectedRooms.length;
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
    final day = showTimedViews && days.contains(_day) ? _day : null;
    final filtered = _query.isNotEmpty || day != null || count > 0;
    final visibleSessions = <Activity, List<ProgrammeSession>>{};
    final matches = scoped.where((item) {
      final sessions = item.sessions
          .where(
            (session) =>
                (day == null || _sessionDay(session) == day) &&
                (selectedRooms.isEmpty ||
                    selectedRooms.contains(session.location.trim())),
          )
          .toList();
      visibleSessions[item] = sessions;
      return ((day == null && selectedRooms.isEmpty) || sessions.isNotEmpty) &&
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

    final rows = <Widget>[];
    void addRow(
      Activity activity, {
      ProgrammeSession? session,
      bool sessionRow = false,
    }) {
      rows.add(
        _ActivityRow(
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
      if (scheduled.isNotEmpty) {
        final timetableDay = day ?? _sessionDay(scheduled.first.session);
        rows.add(
          _RoomTimetable(
            sessions: [
              for (final slot in scheduled)
                if (_sessionDay(slot.session) == timetableDay) slot,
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
          _ProgrammeGroupTitle(
            room.isEmpty ? strings.unpublishedRoom : room,
            allCaps: false,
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
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          strings.programme,
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                    ),
                    if (showTimedViews &&
                        MediaQuery.sizeOf(context).width > 365 &&
                        MediaQuery.textScalerOf(context).scale(14) < 20)
                      Text(
                        strings.conventionTime,
                        style: _programmeMono(theme),
                      ),
                    if (live)
                      IconButton(
                        tooltip: strings.refreshProgramme,
                        onPressed: controller.loading
                            ? null
                            : controller.refresh,
                        icon: const Icon(Icons.refresh),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _ProgrammeSwitch(
                  allLabel: allTab,
                  savedLabel: scheduleTab,
                  savedOnly: savedOnly,
                  onChanged: widget.onViewChanged,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: strings.searchProgramme,
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerLowest,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: _programmeInputBorder(
                      theme.colorScheme.outlineVariant,
                    ),
                    enabledBorder: _programmeInputBorder(
                      theme.colorScheme.outlineVariant,
                    ),
                    focusedBorder: _programmeInputBorder(
                      theme.colorScheme.primary,
                    ),
                  ),
                  textInputAction: TextInputAction.search,
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                ),
                if (showTimedViews) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    key: const Key('programme-day-filter'),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _ProgrammeDateChip(
                          label: strings.programmeAllDates,
                          selected: day == null,
                          onTap: () => setState(() => _day = null),
                        ),
                        for (final localDay in days)
                          _ProgrammeDateChip(
                            label: dates.format(localDay),
                            selected: day == localDay,
                            onTap: () => setState(() => _day = localDay),
                          ),
                      ],
                    ),
                  ),
                ],
                if ((showTimedViews && !savedOnly) ||
                    (formats.isNotEmpty || areas.isNotEmpty))
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (showTimedViews && !savedOnly)
                        for (final (option, label, icon) in [
                          (
                            _ProgrammeLayout.list,
                            strings.listView,
                            Icons.view_agenda_outlined,
                          ),
                          (
                            _ProgrammeLayout.rooms,
                            strings.roomView,
                            Icons.meeting_room_outlined,
                          ),
                          (
                            _ProgrammeLayout.timetable,
                            strings.timetable,
                            Icons.view_week_outlined,
                          ),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            avatar: Icon(icon, size: 18),
                            selected: _layout == option,
                            onSelected: (_) => setState(() => _layout = option),
                          ),
                      if (formats.isNotEmpty ||
                          areas.isNotEmpty ||
                          rooms.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => _openFilters(areas, formats, rooms),
                          icon: const Icon(Icons.tune, size: 20),
                          label: Text(
                            count > 0
                                ? strings.activeProgrammeFilters(count)
                                : strings.filterProgramme,
                          ),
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
      ...rows,
    ];
    return ListView.builder(
      key: const PageStorageKey('programme'),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: content.length + 1,
      itemBuilder: (context, index) => index == 0
          ? header
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: content[index - 1],
            ),
    );
  }

  Future<void> _openFilters(
    Set<String> areas,
    Set<String> formats,
    Set<String> rooms,
  ) async {
    final results = await showModalBottomSheet<_ProgrammeSelection>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (context) => _ProgrammeFilters(
        allAreas: areas.toList()..sort(),
        allFormats: formats.toList()..sort(),
        allRooms: rooms.toList()..sort(),
        selected: (
          areas: _areas.intersection(areas),
          formats: _formats.intersection(formats),
          rooms: _rooms.intersection(rooms),
        ),
      ),
    );
    if (!mounted || results == null) return;
    setState(() {
      _areas = results.areas;
      _formats = results.formats;
      _rooms = results.rooms;
    });
  }

  DateTime _sessionDay(ProgrammeSession session) {
    final time = _startTime(session, widget.edition);
    return DateTime.utc(time.year, time.month, time.day);
  }
}

typedef _ProgrammeSelection = ({
  Set<String> areas,
  Set<String> formats,
  Set<String> rooms,
});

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
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Semantics(
        selected: selected,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            backgroundColor: selected
                ? scheme.primaryContainer
                : scheme.surfaceContainerLowest,
            foregroundColor: selected
                ? scheme.onPrimaryContainer
                : scheme.onSurface,
            side: BorderSide(
              color: selected ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          onPressed: onTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check, size: 16),
                const SizedBox(width: 4),
              ],
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgrammeGroupTitle extends StatelessWidget {
  const _ProgrammeGroupTitle(this.title, {this.allCaps = true});

  final String title;
  final bool allCaps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Semantics(
        header: true,
        child: Text(
          allCaps ? title.toUpperCase() : title,
          style: theme.textTheme.labelMedium?.copyWith(
            letterSpacing: 0.6,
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
    required this.allAreas,
    required this.allFormats,
    required this.allRooms,
    required this.selected,
  });

  final List<String> allAreas;
  final List<String> allFormats;
  final List<String> allRooms;
  final _ProgrammeSelection selected;

  @override
  State<_ProgrammeFilters> createState() => _ProgrammeFiltersState();
}

class _ProgrammeFiltersState extends State<_ProgrammeFilters> {
  late final _areas = {...widget.selected.areas};
  late final _formats = {...widget.selected.formats};
  late final _rooms = {...widget.selected.rooms};

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colours = theme.colorScheme;

    Widget group(String heading, List<String> options, Set<String> selected) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ProgrammeGroupTitle(heading),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final option in options)
                  FilterChip(
                    label: Text(option),
                    selected: selected.contains(option),
                    backgroundColor: colours.surfaceContainerLowest,
                    selectedColor: colours.primaryContainer,
                    shape: const StadiumBorder(),
                    side: BorderSide(
                      color: selected.contains(option)
                          ? colours.primary
                          : colours.outlineVariant,
                    ),
                    onSelected: (enable) => setState(() {
                      if (enable) {
                        selected.add(option);
                      } else {
                        selected.remove(option);
                      }
                    }),
                  ),
              ],
            ),
          ],
        );

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
                if (widget.allAreas.isNotEmpty)
                  group(strings.filterAreas, widget.allAreas, _areas),
                if (widget.allFormats.isNotEmpty)
                  group(strings.filterFormats, widget.allFormats, _formats),
                if (widget.allRooms.isNotEmpty)
                  group(strings.programmeFilterRooms, widget.allRooms, _rooms),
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
                TextButton(
                  onPressed: () => setState(() {
                    _areas.clear();
                    _formats.clear();
                    _rooms.clear();
                  }),
                  child: Text(strings.clearProgrammeFilters),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, (
                    areas: {..._areas},
                    formats: {..._formats},
                    rooms: {..._rooms},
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

typedef _TimetableSlot = ({Activity activity, ProgrammeSession session});

class _RoomTimetable extends StatelessWidget {
  const _RoomTimetable({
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
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    final date = DateFormat('EEE d MMM', strings.localeName);
    final time = DateFormat.Hm(strings.localeName);
    final rooms =
        sessions.map((slot) => slot.session.location.trim()).toSet().toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final starts = <DateTime, Map<String, List<_TimetableSlot>>>{};
    for (final slot in sessions) {
      final startsAt = _startTime(slot.session, edition);
      final room = slot.session.location.trim();
      final byRoom = starts.putIfAbsent(startsAt, () => {});
      byRoom.putIfAbsent(room, () => []).add(slot);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProgrammeGroupTitle(
            strings.timetableDate(date.format(starts.keys.first)),
            allCaps: false,
          ),
          Text(
            strings.timetableHint,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colours.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              horizontalMargin: 0,
              columnSpacing: 8,
              dividerThickness: 0,
              headingTextStyle: theme.textTheme.labelLarge,
              headingRowHeight: 52,
              dataRowMinHeight: 68,
              dataRowMaxHeight: double.infinity,
              columns: [
                DataColumn(label: Text(strings.timetableStarts)),
                for (final room in rooms)
                  DataColumn(
                    label: SizedBox(
                      width: 184,
                      child: Text(
                        room.isEmpty ? strings.unpublishedRoom : room,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
              rows: [
                for (final entry in starts.entries)
                  DataRow(
                    cells: [
                      DataCell(
                        Text(
                          time.format(entry.key),
                          style: _programmeMono(theme),
                        ),
                      ),
                      for (final room in rooms)
                        DataCell(
                          SizedBox(
                            width: 184,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final slot
                                      in entry.value[room] ??
                                          const <_TimetableSlot>[])
                                    _TimetableActivity(
                                      slot: slot,
                                      edition: edition,
                                      controller: controller,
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
        ],
      ),
    );
  }
}

class _TimetableActivity extends StatelessWidget {
  const _TimetableActivity({
    required this.slot,
    required this.edition,
    required this.controller,
  });

  final _TimetableSlot slot;
  final ConferenceEdition edition;
  final ProgrammeController controller;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    final saved = controller.isSaved(slot.activity);
    final ink = saved ? colours.onPrimaryContainer : colours.onSurface;
    final time = _programmeTimeRange(slot.session, edition, strings.localeName);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: saved
            ? colours.primaryContainer
            : colours.surfaceContainerLowest,
        border: Border.all(
          color: saved ? colours.primary : colours.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 0),
            child: Row(
              children: [
                if (saved) ...[
                  Icon(Icons.star_rounded, size: 15, color: ink),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    _formatLabel(slot.activity),
                    style: theme.textTheme.labelSmall?.copyWith(color: ink),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: ink,
              alignment: AlignmentDirectional.centerStart,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              textStyle: theme.textTheme.titleSmall,
            ),
            onPressed: () => openActivityDetails(
              context,
              slot.activity,
              edition,
              controller,
            ),
            child: Text(slot.activity.title),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 9),
            child: Text(
              time,
              style: _programmeMono(theme).copyWith(color: ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    super.key,
    required this.activity,
    required this.edition,
    required this.controller,
    required this.session,
    required this.visibleSessionCount,
    required this.showConflict,
  });

  final Activity activity;
  final ConferenceEdition edition;
  final ProgrammeController controller;
  final ProgrammeSession? session;
  final int visibleSessionCount;
  final bool showConflict;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = strings.localeName;
    final saved = controller.isSaved(activity);
    final current = session;
    final categories = [
      _formatLabel(activity),
      _areaLabel(activity),
      if (visibleSessionCount > 1)
        strings.programmeSessionCount(visibleSessionCount),
    ].where((part) => part.isNotEmpty).join(' · ');
    final whenWhere = current == null
        ? (controller.schedulePublished == false
              ? null
              : strings.unscheduledActivity)
        : [
            DateFormat(
              'EEE d MMM',
              locale,
            ).format(_startTime(current, edition)),
            _programmeTimeRange(current, edition, locale),
            if (current.location.isNotEmpty) current.location,
          ].join(' · ');
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () =>
                    openActivityDetails(context, activity, edition, controller),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(activity.title, style: theme.textTheme.titleMedium),
                      if (categories.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          categories,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (whenWhere != null) ...[
                        const SizedBox(height: 4),
                        Text(whenWhere, style: _programmeMono(theme)),
                      ],
                      if (showConflict)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            strings.overlap,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: _programmeWarning(theme).outline,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: IconButton(
                key: ValueKey('save-${activity.id}'),
                tooltip: saved
                    ? strings.removeSession(activity.title)
                    : strings.saveSession(activity.title),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(48),
                  backgroundColor: saved
                      ? scheme.primaryContainer
                      : Colors.transparent,
                  foregroundColor: saved
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                  shape: const CircleBorder(),
                ),
                isSelected: saved,
                onPressed: controller.saving
                    ? null
                    : () => _toggleSaved(context, controller, activity),
                icon: const Icon(Icons.star_border_rounded),
                selectedIcon: const Icon(Icons.star_rounded),
              ),
            ),
          ],
        ),
        const Divider(height: 1),
      ],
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
    final accent = colourBlind
        ? const Color(0xff145f9b)
        : edition.knudepunktAccent;
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: theme.brightness,
    );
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
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    final date = DateFormat('EEE d MMM', strings.localeName);
    final locations = activity.sessions;
    final compact =
        MediaQuery.sizeOf(context).width < 365 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: colours.surfaceContainerLow,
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
                return Semantics(
                  toggled: saved,
                  child: compact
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
                Semantics(
                  header: true,
                  child: Text(
                    activity.title,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in {
                      _formatLabel(activity),
                      _areaLabel(activity),
                    }.where((label) => label.isNotEmpty))
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colours.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Text(
                            tag,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colours.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (locations.isEmpty)
                  _ProgrammeCallout(
                    title: controller.schedulePublished == false
                        ? strings.scheduleNotPublished
                        : strings.unscheduledActivity,
                    body: strings.programmeUnscheduledDetail,
                    icon: Icons.schedule_outlined,
                  )
                else ...[
                  _DetailHeading(strings.publishedProgrammeSessions),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colours.surfaceContainerLowest,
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
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  date.format(_startTime(session, edition)),
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_programmeTimeRange(session, edition, strings.localeName)} · ${strings.conventionTime}',
                                  style: _programmeMono(theme),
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
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (activity.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _DetailHeading(strings.aboutProgrammeActivity),
                  const SizedBox(height: 8),
                  Text(activity.description, style: theme.textTheme.bodyLarge),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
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
