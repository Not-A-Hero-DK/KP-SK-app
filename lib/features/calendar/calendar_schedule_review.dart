import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'calendar_event.dart';

/// Review a snapshot of the device's My Schedule without changing its stars.
class CalendarScheduleReview extends StatefulWidget {
  const CalendarScheduleReview({
    super.key,
    required this.events,
    required this.onExport,
  });

  final List<CalendarEvent> events;
  final Future<bool> Function(BuildContext, List<CalendarEvent>) onExport;

  @override
  State<CalendarScheduleReview> createState() => _CalendarScheduleReviewState();
}

class _CalendarScheduleReviewState extends State<CalendarScheduleReview> {
  late final _selected = widget.events.map((event) => event.uid).toSet();
  bool _busy = false;

  Future<void> _export() async {
    if (_selected.isEmpty || _busy) return;
    final included = widget.events
        .where((event) => _selected.contains(event.uid))
        .toList();
    setState(() => _busy = true);
    try {
      final exported = await widget.onExport(context, included);
      if (exported && mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dates = DateFormat.MMMMEEEEd(s.localeName);
    final clock = DateFormat.Hm(s.localeName);
    final groups = <DateTime, List<CalendarEvent>>{};
    for (final event in widget.events) {
      final time = event.eventLocalStart;
      final day = DateTime.utc(time.year, time.month, time.day);
      groups.putIfAbsent(day, () => []).add(event);
    }
    final days = groups.keys.toList()..sort();
    final count = _selected.length;
    final total = widget.events.length;
    final longTitle =
        MediaQuery.sizeOf(context).width < 440 &&
        MediaQuery.textScalerOf(context).scale(20) >= 30;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: longTitle ? 100 : null,
        title: Text(s.calendarExportMySchedule),
        backgroundColor: colors.surfaceContainerLow,
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    border: Border.all(color: colors.outlineVariant),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.download_done_outlined,
                              color: colors.onSurfaceVariant,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.calendarReviewLocalSource,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(s.calendarReviewIntro),
                        const SizedBox(height: 6),
                        Text(
                          s.calendarExportExplanation,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      key: const Key('calendar-review-select-all'),
                      onPressed: _busy || count == total
                          ? null
                          : () => setState(
                              () => _selected.addAll(
                                widget.events.map((event) => event.uid),
                              ),
                            ),
                      child: Text(s.calendarReviewSelectAll),
                    ),
                    TextButton(
                      key: const Key('calendar-review-clear-all'),
                      onPressed: _busy || count == 0
                          ? null
                          : () => setState(_selected.clear),
                      child: Text(s.calendarReviewClearAll),
                    ),
                  ],
                ),
                for (final day in days) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
                    child: Semantics(
                      header: true,
                      child: Text(
                        dates.format(day),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                  Material(
                    color: colors.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      side: BorderSide(color: colors.outlineVariant),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final (index, event) in groups[day]!.indexed) ...[
                          if (index > 0) const Divider(height: 1),
                          CheckboxListTile(
                            key: ValueKey('calendar-review-${event.uid}'),
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding:
                                const EdgeInsetsDirectional.fromSTEB(
                                  8,
                                  4,
                                  12,
                                  4,
                                ),
                            value: _selected.contains(event.uid),
                            onChanged: _busy
                                ? null
                                : (included) => setState(() {
                                    if (included == true) {
                                      _selected.add(event.uid);
                                    } else {
                                      _selected.remove(event.uid);
                                    }
                                  }),
                            title: Text(
                              event.title,
                              style: theme.textTheme.titleSmall,
                            ),
                            subtitle: Text(
                              [
                                '${clock.format(event.eventLocalStart)}'
                                    ' – ${clock.format(event.eventLocalEnd)}',
                                if (event.location.isNotEmpty) event.location,
                              ].join('\n'),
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
        ),
      ),
      bottomNavigationBar: ColoredBox(
        color: colors.surfaceContainerLow,
        child: SafeArea(
          top: false,
          child: Align(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        s.calendarReviewSelected(count, total),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 6),
                    FilledButton(
                      key: const Key('calendar-review-export'),
                      onPressed: count == 0 || _busy ? null : _export,
                      child: Text(
                        s.calendarReviewExport,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    TextButton(
                      key: const Key('calendar-review-cancel'),
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(
                        MaterialLocalizations.of(context).cancelButtonLabel,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
