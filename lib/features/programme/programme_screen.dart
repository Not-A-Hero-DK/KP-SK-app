import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import 'programme.dart';

extension ConferenceEventLabel on ConferenceEvent {
  String label(AppLocalizations strings) => switch (this) {
    ConferenceEvent.aWeek => strings.aWeek,
    ConferenceEvent.knudepunkt => strings.knudepunkt,
  };
}

extension on ProgrammeFormat {
  String label(AppLocalizations strings) => switch (this) {
    ProgrammeFormat.presentation => strings.presentation,
    ProgrammeFormat.panel => strings.panel,
    ProgrammeFormat.conversation => strings.conversation,
    ProgrammeFormat.workshop => strings.workshop,
    ProgrammeFormat.larp => strings.larp,
    ProgrammeFormat.roomParty => strings.roomParty,
    ProgrammeFormat.miscellaneous => strings.miscellaneous,
  };

  IconData get icon => switch (this) {
    ProgrammeFormat.presentation => Icons.campaign_outlined,
    ProgrammeFormat.panel => Icons.groups_outlined,
    ProgrammeFormat.conversation => Icons.forum_outlined,
    ProgrammeFormat.workshop => Icons.handyman_outlined,
    ProgrammeFormat.larp => Icons.theater_comedy_outlined,
    ProgrammeFormat.roomParty => Icons.celebration_outlined,
    ProgrammeFormat.miscellaneous => Icons.interests_outlined,
  };
}

extension on ProgrammeArea {
  String label(AppLocalizations strings) => switch (this) {
    ProgrammeArea.recreational => strings.recreational,
    ProgrammeArea.operation => strings.operation,
    ProgrammeArea.engineering => strings.engineering,
    ProgrammeArea.navigation => strings.navigation,
    ProgrammeArea.research => strings.research,
  };
}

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

class _ProgrammeScreenState extends State<ProgrammeScreen> {
  ConferenceEvent? _event;
  DateTime? _day;
  ProgrammeFormat? _format;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final date = DateFormat.MMMEd(strings.localeName);
    final activities = widget.controller.activities;
    final scoped = activities.where(
      (item) => _event == null || item.event == _event,
    );
    final days = scoped
        .map((item) => widget.edition.eventDay(item.start))
        .toSet();
    final formats = scoped.map((item) => item.format).toSet();

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, child) {
        final matches = scoped.where((item) {
          return (_day == null ||
                  widget.edition.eventDay(item.start) == _day) &&
              (_format == null || item.format == _format) &&
              (!widget.savedOnly || widget.controller.isSaved(item)) &&
              [
                item.title,
                item.room,
                item.format.label(strings),
                item.area.label(strings),
              ].any((value) => value.toLowerCase().contains(_query));
        });
        final byDay = <DateTime, List<Activity>>{};
        for (final activity in matches) {
          final day = widget.edition.eventDay(activity.start);
          byDay.putIfAbsent(day, () => []).add(activity);
        }

        return ListView(
          key: const PageStorageKey('programme'),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Text(strings.programme, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text(strings.preview, style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(strings.fullProgramme),
                  selected: !widget.savedOnly,
                  onSelected: (_) => widget.onViewChanged(false),
                ),
                ChoiceChip(
                  label: Text(strings.mySchedule),
                  selected: widget.savedOnly,
                  onSelected: (_) => widget.onViewChanged(true),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(strings.allEvents),
                  selected: _event == null,
                  onSelected: (_) => _selectEvent(null),
                ),
                for (final event in ConferenceEvent.values.reversed)
                  ChoiceChip(
                    label: Text(event.label(strings)),
                    selected: _event == event,
                    onSelected: (_) => _selectEvent(event),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: InputDecoration(
                labelText: strings.searchProgramme,
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.search,
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              children: [
                DropdownButton<DateTime>(
                  key: const Key('programme-day-filter'),
                  value: _day,
                  hint: Text(strings.allDays),
                  onChanged: (day) => setState(() => _day = day),
                  items: [
                    DropdownMenuItem(child: Text(strings.allDays)),
                    for (final day in days)
                      DropdownMenuItem(
                        value: day,
                        child: Text(date.format(day)),
                      ),
                  ],
                ),
                DropdownButton<ProgrammeFormat>(
                  key: const Key('programme-format-filter'),
                  value: _format,
                  hint: Text(strings.allFormats),
                  onChanged: (format) => setState(() => _format = format),
                  items: [
                    DropdownMenuItem(child: Text(strings.allFormats)),
                    for (final format in formats)
                      DropdownMenuItem(
                        value: format,
                        child: Text(format.label(strings)),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(strings.eventTime, style: theme.textTheme.bodySmall),
            if (byDay.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  widget.savedOnly
                      ? strings.emptySaved
                      : strings.emptyProgramme,
                ),
              ),
            for (final day in byDay.entries) ...[
              const SizedBox(height: 20),
              Text(date.format(day.key), style: theme.textTheme.titleLarge),
              for (final activity in day.value)
                _ActivityRow(
                  activity: activity,
                  edition: widget.edition,
                  controller: widget.controller,
                  showConflict:
                      widget.savedOnly &&
                      widget.controller.hasConflict(activity),
                ),
            ],
          ],
        );
      },
    );
  }

  void _selectEvent(ConferenceEvent? event) {
    setState(() {
      _event = event;
      _day = null;
      _format = null;
    });
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.activity,
    required this.edition,
    required this.controller,
    required this.showConflict,
  });

  final Activity activity;
  final ConferenceEdition edition;
  final ProgrammeController controller;
  final bool showConflict;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final time = DateFormat.Hm(strings.localeName);
    final saved = controller.isSaved(activity);
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (context) => _ActivityDetails(
                      activity: activity,
                      edition: edition,
                      controller: controller,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(time.format(edition.eventTime(activity.start))),
                          EventBadge(event: activity.event, edition: edition),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(activity.title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        '${activity.format.label(strings)} · ${activity.room}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      if (showConflict)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            strings.overlap,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              key: ValueKey('save-${activity.id}'),
              tooltip: saved
                  ? strings.removeSession(activity.title)
                  : strings.saveSession(activity.title),
              isSelected: saved,
              onPressed: controller.saving
                  ? null
                  : () => _toggleSaved(context, controller, activity),
              icon: const Icon(Icons.star_border_rounded),
              selectedIcon: Icon(
                Icons.star_rounded,
                color: theme.colorScheme.primary,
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
  const EventBadge({super.key, required this.event, required this.edition});

  final ConferenceEvent event;
  final ConferenceEdition edition;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isWeek = event == ConferenceEvent.aWeek;
    final accent = isWeek ? edition.aWeekAccent : edition.knudepunktAccent;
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
        child: Text(
          event.label(strings),
          style: theme.textTheme.labelMedium?.copyWith(
            color: scheme.onPrimaryContainer,
          ),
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
    final time = DateFormat.Hm(strings.localeName);
    final day = DateFormat.MMMMEEEEd(strings.localeName);
    final start = edition.eventTime(activity.start);
    final end = edition.eventTime(activity.end);
    return Scaffold(
      appBar: AppBar(title: Text(strings.programme)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: EventBadge(event: activity.event, edition: edition),
          ),
          const SizedBox(height: 14),
          Text(activity.title, style: theme.textTheme.headlineMedium),
          const SizedBox(height: 10),
          Text(day.format(start)),
          Text(
            '${time.format(start)}–${time.format(end)} · ${strings.eventTime}',
          ),
          Text(activity.room),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Chip(
                avatar: Icon(activity.format.icon, size: 18),
                label: Text(activity.format.label(strings)),
              ),
              Chip(label: Text(activity.area.label(strings))),
              Chip(label: Text(strings.complexity(activity.complexity))),
              Chip(label: Text(strings.interaction(activity.interaction))),
            ],
          ),
          const SizedBox(height: 18),
          Text(activity.description, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
          Text(strings.previewNotice, style: theme.textTheme.bodySmall),
          const SizedBox(height: 24),
          ListenableBuilder(
            listenable: controller,
            builder: (context, child) {
              final saved = controller.isSaved(activity);
              return FilledButton.tonalIcon(
                onPressed: controller.saving
                    ? null
                    : () => _toggleSaved(context, controller, activity),
                icon: Icon(
                  saved ? Icons.star_rounded : Icons.star_border_rounded,
                ),
                label: Text(
                  saved ? strings.removeSavedActivity : strings.saveActivity,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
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
