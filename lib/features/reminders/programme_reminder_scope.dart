import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../backend/api_models.dart';
import '../programme/programme.dart';
import 'programme_reminder_scheduler.dart';

export 'programme_reminder_scheduler.dart'
    show ProgrammeReminderScheduler, programmeReminderLeadChoices;

/// Reconcile local notifications on source changes, preference changes, and
/// app resume. Locale changes also update already scheduled messages.
class ProgrammeReminderScope extends StatefulWidget {
  const ProgrammeReminderScope({
    super.key,
    required this.scheduler,
    required this.controller,
    required this.leadMinutes,
    required this.registered,
    required this.child,
    this.permissionRevision = 0,
  });

  final ProgrammeReminderScheduler scheduler;
  final ProgrammeController controller;
  final int? leadMinutes;
  final int permissionRevision;
  final List<ProgrammeItem>? registered;
  final Widget child;

  @override
  State<ProgrammeReminderScope> createState() => _ProgrammeReminderScopeState();
}

class _ProgrammeReminderScopeState extends State<ProgrammeReminderScope>
    with WidgetsBindingObserver {
  bool _queued = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_schedule);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  @override
  void didUpdateWidget(covariant ProgrammeReminderScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_schedule);
      widget.controller.addListener(_schedule);
    }
    if (widget.controller != oldWidget.controller ||
        widget.scheduler != oldWidget.scheduler ||
        widget.leadMinutes != oldWidget.leadMinutes ||
        widget.registered != oldWidget.registered ||
        widget.permissionRevision != oldWidget.permissionRevision) {
      _schedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule();
  }

  void _schedule() {
    if (_queued || !mounted || !widget.scheduler.supported) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted) return;
      final strings = AppLocalizations.of(context)!;
      final time = DateFormat.Hm(strings.localeName);
      unawaited(
        widget.scheduler.sync(
          controller: widget.controller,
          registered: widget.registered,
          leadMinutes: widget.leadMinutes,
          body: (start, room) =>
              strings.programmeReminderBody(time.format(start), room),
          noRoom: strings.programmeReminderNoRoom,
          channel: strings.programmeReminders,
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    // Listen to the inherited locale even though the body is rendered in a
    // post-frame callback instead of in this widget.
    Localizations.localeOf(context);
    return widget.child;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
