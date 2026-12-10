import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../backend/api_models.dart';
import '../programme/programme.dart';
import 'calendar_event.dart';
import 'calendar_file_stub.dart'
    if (dart.library.js_interop) 'calendar_file_web.dart';
import 'calendar_schedule_review.dart';

const _channel = MethodChannel('kp_sk/calendar');

bool get _native =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Future<bool> _shareFile(List<CalendarEvent> events) async {
  try {
    final contents = buildCalendarFile(events);
    if (_native) {
      return await _channel.invokeMethod<bool>('shareFile', contents) ?? false;
    }
    return downloadCalendarFile(contents);
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

void _showMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Add a session to the calendar, with a chooser for repeated programme items.
class CalendarExportButton extends StatefulWidget {
  const CalendarExportButton({
    super.key,
    required this.activity,
    this.session,
    this.edition = ConferenceEdition.kp2027,
  });

  final Activity activity;
  final ProgrammeSession? session;
  final ConferenceEdition edition;

  @override
  State<CalendarExportButton> createState() => _CalendarExportButtonState();
}

class _CalendarExportButtonState extends State<CalendarExportButton> {
  bool _busy = false;

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    final strings = AppLocalizations.of(context)!;
    try {
      final sessions = _sessions;
      final session = sessions.length == 1
          ? sessions.single
          : await _chooseSession(sessions, strings);
      if (session == null || !mounted) return;
      final event = CalendarEvent.fromSession(
        widget.activity,
        session,
        eventLocalTime: widget.edition.eventTime,
      );
      if (_native) {
        try {
          if (await _channel.invokeMethod<bool>(
                'compose',
                event.toPlatform(),
              ) ==
              true) {
            return;
          }
        } on PlatformException {
          // A compatible calendar app may not be installed.
        } on MissingPluginException {
          // Development hosts can still offer the file where supported.
        }
      }
      if (!mounted) return;
      if (!await _shareFile([event]) && mounted) {
        _showMessage(context, strings.calendarExportFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<ProgrammeSession> get _sessions {
    if (widget.session case final session?) {
      return widget.activity.sessions.contains(session) &&
              canExportSession(session)
          ? [session]
          : const [];
    }
    return widget.activity.sessions.where(canExportSession).toList();
  }

  Future<ProgrammeSession?> _chooseSession(
    List<ProgrammeSession> sessions,
    AppLocalizations strings,
  ) {
    ProgrammeSession? selection;
    return showDialog<ProgrammeSession>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final date = DateFormat.yMMMEd(strings.localeName);
          final time = DateFormat.Hm(strings.localeName);
          final theme = Theme.of(context);
          return AlertDialog(
            scrollable: true,
            title: Text(strings.calendarAddSession),
            content: RadioGroup<ProgrammeSession>(
              groupValue: selection,
              onChanged: (value) => update(() => selection = value),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, session) in sessions.indexed) ...[
                    if (index > 0) const Divider(height: 1),
                    RadioListTile<ProgrammeSession>(
                      value: session,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        date.format(widget.edition.eventTime(session.start)),
                        style: theme.textTheme.titleSmall,
                      ),
                      subtitle: Text(
                        [
                          '${time.format(widget.edition.eventTime(session.start))}'
                              ' – ${time.format(widget.edition.eventTime(session.end))}',
                          if (session.location.isNotEmpty) session.location,
                        ].join('\n'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  MaterialLocalizations.of(context).cancelButtonLabel,
                ),
              ),
              FilledButton(
                onPressed: selection == null
                    ? null
                    : () => Navigator.pop(context, selection),
                child: Text(
                  _native
                      ? strings.calendarAddSession
                      : strings.calendarExportFile,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_sessions.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: _busy ? null : _export,
      icon: const Icon(Icons.event_available_outlined),
      label: Text(AppLocalizations.of(context)!.calendarAddSession),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: scheme.onSurface,
        backgroundColor: scheme.surfaceContainerLow,
        side: BorderSide(color: scheme.outline),
      ),
    );
  }
}

enum _ExportChoice { calendar, file }

Future<bool> _exportEvents(
  BuildContext context,
  List<CalendarEvent> events,
) async {
  if (events.isEmpty) return false;
  final strings = AppLocalizations.of(context)!;
  final choice = await showDialog<_ExportChoice>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(strings.calendarExportConfirm(events.length)),
      content: Text(strings.calendarExportExplanation),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        if (_native)
          TextButton(
            onPressed: () => Navigator.pop(context, _ExportChoice.file),
            child: Text(strings.calendarExportFile),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _native ? _ExportChoice.calendar : _ExportChoice.file,
          ),
          child: Text(
            _native ? strings.calendarAddSession : strings.calendarExportFile,
          ),
        ),
      ],
    ),
  );
  if (!context.mounted || choice == null) return false;
  if (choice == _ExportChoice.file) {
    return _exportFile(context, events, strings);
  }

  try {
    String? calendarId;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final calendars = await _channel.invokeListMethod<Object?>('calendars');
      if (!context.mounted) return false;
      if (calendars == null || calendars.isEmpty) {
        return await _offerFile(context, events, strings);
      }
      calendarId = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(strings.calendarSelectTitle),
          children: [
            for (final calendar in calendars.whereType<Map>())
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, calendar['id']),
                child: Text(calendar['label'] as String),
              ),
          ],
        ),
      );
      if (calendarId == null || !context.mounted) return false;
    }
    final saved = await _channel.invokeMethod<int>('addAll', {
      'calendarId': ?calendarId,
      'events': events.map((event) => event.toPlatform()).toList(),
    });
    if (!context.mounted) return false;
    if (saved == events.length) {
      _showMessage(context, strings.calendarExportAdded(saved!));
      return true;
    }
    _showMessage(context, strings.calendarExportFailed);
    return false;
  } on PlatformException catch (error) {
    if (!context.mounted) return false;
    // Don't suggest re-importing the full file if the native provider may
    // have committed part of a write before it reported an error.
    if (error.code == 'calendar_write_uncertain') {
      _showMessage(context, strings.calendarExportFailed);
      return false;
    }
    return _offerFile(context, events, strings);
  } on MissingPluginException {
    if (!context.mounted) return false;
    return _offerFile(context, events, strings);
  }
}

Future<bool> _exportFile(
  BuildContext context,
  List<CalendarEvent> events,
  AppLocalizations strings,
) async {
  final exported = await _shareFile(events);
  if (!exported && context.mounted) {
    _showMessage(context, strings.calendarExportFailed);
  }
  return exported;
}

Future<bool> _offerFile(
  BuildContext context,
  List<CalendarEvent> events,
  AppLocalizations strings,
) async {
  final selected = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(strings.calendarExportFailed),
      content: Text(strings.calendarDirectUnavailable),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(strings.calendarExportFile),
        ),
      ],
    ),
  );
  if (selected != true || !context.mounted) return false;
  return _exportFile(context, events, strings);
}

class CalendarProgrammeTile extends StatefulWidget {
  const CalendarProgrammeTile({
    super.key,
    required this.activities,
    this.edition = ConferenceEdition.kp2027,
    this.sessionGroup = false,
  });

  final List<Activity> activities;
  final ConferenceEdition edition;
  final bool sessionGroup;

  @override
  State<CalendarProgrammeTile> createState() => _CalendarProgrammeTileState();
}

class _CalendarProgrammeTileState extends State<CalendarProgrammeTile> {
  bool _busy = false;

  Future<void> _open(List<CalendarEvent> events) async {
    if (_busy || events.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (widget.sessionGroup) {
        await _exportEvents(context, events);
      } else {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) =>
                CalendarScheduleReview(events: events, onExport: _exportEvents),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final events = calendarEvents(
      widget.activities.where((activity) => activity.programmeItem.approved),
      eventLocalTime: widget.edition.eventTime,
    );
    if (widget.sessionGroup) {
      if (events.length < 2) return const SizedBox.shrink();
      return OutlinedButton.icon(
        onPressed: _busy ? null : () => _open(events),
        icon: const Icon(Icons.event_available_outlined),
        label: Text(strings.calendarAddAllSessions),
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
      );
    }
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: const Icon(Icons.calendar_today_outlined),
        title: Text(strings.calendarExportMySchedule),
        subtitle: Text(
          events.isEmpty
              ? strings.calendarExportEmpty
              : strings.calendarReviewTileSubtitle,
        ),
        trailing: const Icon(Icons.chevron_right),
        enabled: events.isNotEmpty && !_busy,
        onTap: events.isNotEmpty && !_busy ? () => _open(events) : null,
      ),
    );
  }
}
