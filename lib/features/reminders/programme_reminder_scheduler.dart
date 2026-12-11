import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../app/edition.dart';
import '../backend/api_models.dart';
import '../programme/programme.dart';

const programmeReminderLeadChoices = [5, 10, 15, 20, 25, 30, 45, 60, 90, 120];
const _reminderLimit = 48; // Leave room under the iOS 64-request limit.
const _payloadPrefix = 'kp-program-reminder-v1:';
const _idPrefix = 0x40000000;
const _idMask = 0x3fffffff;
const _testReminderId = 0x3ffffffe;
const _reminderChannel = 'kp_program_reminders';

enum ProgrammeReminderPermission {
  unsupported,
  unavailable,
  enabled,
  disabled,
  channelDisabled,
}

enum ProgrammeTestReminderResult { sent, permissionRequired, failed }

/// Storage and permissions belong to the operating system, not to FCM.
abstract interface class ProgrammeReminderDriver {
  bool get supported;
  Future<bool> requestPermission();
  Future<bool> hasPermission();
  Future<bool> reminderChannelEnabled();
  Future<bool> openSettings({required bool remindersOnly});
  Future<void> showTest({
    required int id,
    required String title,
    required String body,
    required String channel,
  });
  Future<List<PendingProgrammeReminder>> pending();
  Future<void> put(PlannedProgrammeReminder reminder);
  Future<void> cancel(int id);
}

class PendingProgrammeReminder {
  const PendingProgrammeReminder(this.id, this.payload);

  final int id;
  final String? payload;
}

class PlannedProgrammeReminder {
  const PlannedProgrammeReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.channel,
    required this.payload,
  });

  final int id;
  final DateTime at;
  final String title;
  final String body;
  final String channel;
  final String payload;
}

typedef ProgrammeReminderBody = String Function(
  DateTime eventClockTime,
  String room,
);

class ProgrammeReminderScheduler {
  ProgrammeReminderScheduler({
    ProgrammeReminderDriver? driver,
    DateTime Function()? now,
    this.edition = ConferenceEdition.kp2027,
  }) : _driver = driver ?? _PlatformProgrammeReminderDriver(),
       _now = now ?? DateTime.now;

  final ProgrammeReminderDriver _driver;
  final ConferenceEdition edition;
  final DateTime Function() _now;
  Future<void> _queue = Future.value();

  bool get supported => _driver.supported;

  /// Call only from the user's deliberate Settings action, never on launch.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    try {
      return await _driver.hasPermission() || await _driver.requestPermission();
    } catch (_) {
      return false;
    }
  }

  /// Read the current OS state without asking for permission.
  Future<ProgrammeReminderPermission> notificationPermission() async {
    if (!supported) return ProgrammeReminderPermission.unsupported;
    try {
      if (!await _driver.hasPermission()) {
        return ProgrammeReminderPermission.disabled;
      }
      return await _driver.reminderChannelEnabled()
          ? ProgrammeReminderPermission.enabled
          : ProgrammeReminderPermission.channelDisabled;
    } catch (_) {
      return ProgrammeReminderPermission.unavailable;
    }
  }

  Future<bool> openNotificationSettings({required bool remindersOnly}) async {
    if (!supported) return false;
    try {
      return await _driver.openSettings(remindersOnly: remindersOnly);
    } catch (_) {
      return false;
    }
  }

  /// Send one sample now. It does not enroll in push notifications, alter
  /// routine reminders, or use a conference session's ID or payload.
  Future<ProgrammeTestReminderResult> showTestReminder({
    required String title,
    required String body,
    required String channel,
  }) async {
    switch (await notificationPermission()) {
      case ProgrammeReminderPermission.disabled:
      case ProgrammeReminderPermission.channelDisabled:
        return ProgrammeTestReminderResult.permissionRequired;
      case ProgrammeReminderPermission.unavailable:
      case ProgrammeReminderPermission.unsupported:
        return ProgrammeTestReminderResult.failed;
      case ProgrammeReminderPermission.enabled:
        try {
          await _driver.showTest(
            id: _testReminderId,
            title: title,
            body: body,
            channel: channel,
          );
          return ProgrammeTestReminderResult.sent;
        } catch (_) {
          return ProgrammeTestReminderResult.failed;
        }
    }
  }

  /// null [registered] is unresolved, including cold-start offline use.
  /// Supply [] on confirmed sign-out or a successful empty account result.
  Future<void> sync({
    required ProgrammeController controller,
    required List<ProgrammeItem>? registered,
    required int? leadMinutes,
    required ProgrammeReminderBody body,
    required String noRoom,
    required String channel,
  }) {
    if (!supported) return Future.value();
    final unpublished = controller.schedulePublished == false;
    final publicKnown =
        controller.activities.isNotEmpty ||
        controller.lastOnlineRefreshAt != null;
    final starred = [
      for (final item in controller.activities.where(controller.isSaved))
        item.programmeItem,
    ];
    // Snapshot account changes separately from public favourites.
    final account = registered == null
        ? null
        : List<ProgrammeItem>.of(registered);
    return _queue = _queue.then((_) async {
      try {
        await _reconcile(
          unpublished: unpublished,
          publicKnown: publicKnown,
          starred: starred,
          registered: account,
          leadMinutes: leadMinutes,
          body: body,
          noRoom: noRoom,
          channel: channel,
        );
      } catch (_) {
        // A missing/disabled platform service must never block the app.
        // Leave the last valid OS schedule in place; retry on the next change.
      }
    });
  }

  Future<void> _reconcile({
    required bool unpublished,
    required bool publicKnown,
    required List<ProgrammeItem> starred,
    required List<ProgrammeItem>? registered,
    required int? leadMinutes,
    required ProgrammeReminderBody body,
    required String noRoom,
    required String channel,
  }) async {
    final pending = await _driver.pending();
    final existing = <String, (int, _ScheduleStamp)>{};
    final otherIds = <int>{};
    for (final entry in pending) {
      final stamp = _ScheduleStamp.parse(entry.payload);
      if (stamp == null || entry.id & _idPrefix == 0) {
        otherIds.add(entry.id);
      } else {
        existing[stamp.key] = (entry.id, stamp);
      }
    }
    if (unpublished ||
        leadMinutes == null ||
        !programmeReminderLeadChoices.contains(leadMinutes)) {
      for (final (id, _) in existing.values) {
        await _driver.cancel(id);
      }
      return;
    }
    if (!await _driver.hasPermission()) return;

    final now = _now().toUtc();
    final byKey = <String, _Occurrence>{};
    void add(ProgrammeItem item, {required bool account}) {
      final title = item.name.trim();
      if (!item.approved || title.isEmpty) return;
      for (final session in item.sessions) {
        final start = session.start.toUtc();
        final trigger = start.subtract(Duration(minutes: leadMinutes));
        if (!session.end.isAfter(start) || !trigger.isAfter(now)) continue;
        final room = session.location.trim();
        final key = _digest([item.id, start.millisecondsSinceEpoch, room]);
        final previous = byKey[key];
        byKey[key] = _Occurrence(
          key: key,
          trigger: trigger,
          title: title,
          wallTime: edition.eventTime(start),
          room: room,
          starred: !account || (previous?.starred ?? false),
          registered: account || (previous?.registered ?? false),
        );
      }
    }

    // Public feed metadata wins if both sources describe the same occurrence.
    for (final item in registered ?? const <ProgrammeItem>[]) {
      add(item, account: true);
    }
    for (final item in starred) {
      add(item, account: false);
    }

    // No HTTP call on offline/resume. A trusted pending request remains useful
    // while a source is unresolved, but it does not override a confirmed
    // sign-out or a newly selected lead time.
    final keep = <String, DateTime>{};
    for (final MapEntry(key: key, value: (_, stamp)) in existing.entries) {
      if (stamp.leadMinutes != leadMinutes || !stamp.trigger.isAfter(now)) {
        continue;
      }
      final keepRegistered = registered == null && stamp.registered;
      final keepStarred = !publicKnown && stamp.starred;
      if (byKey[key] case final occurrence?) {
        byKey[key] = occurrence.withSources(
          starred: occurrence.starred || keepStarred,
          registered: occurrence.registered || keepRegistered,
        );
      } else if (keepRegistered || keepStarred) {
        keep[key] = stamp.trigger;
      }
    }
    final times = <String, DateTime>{
      ...keep,
      for (final occurrence in byKey.values) occurrence.key: occurrence.trigger,
    };
    final keys = times.keys.toList()
      ..sort((a, b) {
        final comparison = times[a]!.compareTo(times[b]!);
        return comparison == 0 ? a.compareTo(b) : comparison;
      });
    final selected = keys.take(_reminderLimit).toSet();
    for (final MapEntry(key: key, value: (id, _)) in existing.entries) {
      if (!selected.contains(key)) await _driver.cancel(id);
    }
    final usedIds = {
      ...otherIds,
      for (final key in selected)
        if (existing[key] case final value?) value.$1,
    };
    for (final key in selected) {
      final occurrence = byKey[key];
      if (occurrence == null) continue;
      final content = body(
        occurrence.wallTime,
        occurrence.room.isEmpty ? noRoom : occurrence.room,
      );
      final stamp = _ScheduleStamp(
        key: key,
        trigger: occurrence.trigger,
        leadMinutes: leadMinutes,
        starred: occurrence.starred,
        registered: occurrence.registered,
        revision: _digest([occurrence.title, content, channel]),
      );
      final entry = existing[key];
      final payload = stamp.toPayload();
      if (entry?.$2.toPayload() == payload) continue;
      if (!occurrence.trigger.isAfter(_now().toUtc())) continue;
      var id =
          entry?.$1 ??
          (_idPrefix | (int.parse(key.substring(0, 8), radix: 16) & _idMask));
      if (entry == null) {
        while (!usedIds.add(id)) {
          id = _idPrefix | ((id + 1) & _idMask);
        }
      }
      // Replace same-ID requests rather than cancel them before scheduling.
      await _driver.put(
        PlannedProgrammeReminder(
          id: id,
          at: occurrence.trigger,
          title: occurrence.title,
          body: content,
          channel: channel,
          payload: payload,
        ),
      );
    }
  }
}

String _digest(List<Object> parts) =>
    sha256.convert(utf8.encode(jsonEncode(parts))).toString();

class _Occurrence {
  const _Occurrence({
    required this.key,
    required this.trigger,
    required this.title,
    required this.wallTime,
    required this.room,
    required this.starred,
    required this.registered,
  });

  final String key;
  final DateTime trigger;
  final String title;
  final DateTime wallTime;
  final String room;
  final bool starred;
  final bool registered;

  _Occurrence withSources({required bool starred, required bool registered}) =>
      _Occurrence(
        key: key,
        trigger: trigger,
        title: title,
        wallTime: wallTime,
        room: room,
        starred: starred,
        registered: registered,
      );
}

class _ScheduleStamp {
  const _ScheduleStamp({
    required this.key,
    required this.trigger,
    required this.leadMinutes,
    required this.starred,
    required this.registered,
    required this.revision,
  });

  final String key;
  final DateTime trigger;
  final int leadMinutes;
  final bool starred;
  final bool registered;
  final String revision;

  String toPayload() =>
      '$_payloadPrefix${jsonEncode([key, trigger.millisecondsSinceEpoch, leadMinutes, starred, registered, revision])}';

  static _ScheduleStamp? parse(String? payload) {
    if (payload == null || !payload.startsWith(_payloadPrefix)) return null;
    try {
      return switch (jsonDecode(payload.substring(_payloadPrefix.length))) {
        [
          String key,
          int trigger,
          int lead,
          bool saved,
          bool registered,
          String revision,
        ]
            when RegExp(r'^[0-9a-f]{64}$').hasMatch(key) =>
          _ScheduleStamp(
            key: key,
            trigger: DateTime.fromMillisecondsSinceEpoch(trigger, isUtc: true),
            leadMinutes: lead,
            starred: saved,
            registered: registered,
            revision: revision,
          ),
        _ => null,
      };
    } catch (_) {
      return null;
    }
  }
}

class _PlatformProgrammeReminderDriver implements ProgrammeReminderDriver {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;

  @override
  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _initialize() => _initialization ??= _plugin
      .initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('kp_notification'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      )
      .then<void>(
        (_) {},
        onError: (Object error, StackTrace stack) {
          _initialization = null;
          Error.throwWithStackTrace(error, stack);
        },
      );

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> hasPermission() async {
    await _initialize();
    if (_android case final android?) {
      return await android.areNotificationsEnabled() ?? false;
    }
    final permissions = await _ios?.checkPermissions();
    return permissions?.isEnabled == true ||
        permissions?.isProvisionalEnabled == true;
  }

  @override
  Future<bool> requestPermission() async {
    await _initialize();
    if (_android case final android?) {
      return await android.requestNotificationsPermission() ?? false;
    }
    return await _ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  @override
  Future<bool> reminderChannelEnabled() async {
    await _initialize();
    final channels = await _android?.getNotificationChannels();
    return channels
            ?.where((channel) => channel.id == _reminderChannel)
            .firstOrNull
            ?.importance !=
        Importance.none;
  }

  @override
  Future<bool> openSettings({required bool remindersOnly}) async =>
      await const MethodChannel('kp_sk/notification_settings')
          .invokeMethod<bool>(
            'openSettings',
            remindersOnly ? _reminderChannel : null,
          ) ??
      false;

  NotificationDetails _notificationDetails(String channel) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          _reminderChannel,
          channel,
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
        ),
        iOS: const DarwinNotificationDetails(),
      );

  @override
  Future<void> showTest({
    required int id,
    required String title,
    required String body,
    required String channel,
  }) async {
    await _initialize();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _notificationDetails(channel),
    );
  }

  @override
  Future<List<PendingProgrammeReminder>> pending() async {
    await _initialize();
    return [
      for (final entry in await _plugin.pendingNotificationRequests())
        PendingProgrammeReminder(entry.id, entry.payload),
    ];
  }

  @override
  Future<void> put(PlannedProgrammeReminder reminder) => _plugin.zonedSchedule(
    id: reminder.id,
    scheduledDate: tz.TZDateTime.from(reminder.at, tz.UTC),
    // Use inexact alarms rather than requesting Play-restricted exact alarms.
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    notificationDetails: _notificationDetails(reminder.channel),
    title: reminder.title,
    body: reminder.body,
    payload: reminder.payload,
  );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
}
