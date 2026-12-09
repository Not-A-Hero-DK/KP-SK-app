import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';

/// Public event announcements, separate from on-device schedule reminders.
class PushUpdate {
  const PushUpdate({this.id, this.title = '', this.body = ''});

  final String? id;
  final String title;
  final String body;

  PushUpdate? get normalized {
    final trimmedTitle = title.trim();
    final trimmedBody = body.trim();
    if (trimmedTitle.isEmpty && trimmedBody.isEmpty) return null;
    return PushUpdate(id: id, title: trimmedTitle, body: trimmedBody);
  }
}

class PushInboxEntry {
  const PushInboxEntry(this.update, {required this.unread});

  final PushUpdate update;
  final bool unread;
}

abstract interface class PushInboxStore {
  Future<List<PushInboxEntry>> load();
  Future<void> save(List<PushInboxEntry> entries);
  Future<Map<String, PushUpdate?>> pending();
  Future<void> acknowledge(Iterable<String> names);
}

abstract interface class PushUpdateSource {
  bool get enabled;
  Future<bool> requestPermission();
  Future<void> enable();
  Future<void> disable();
  Stream<PushUpdate> get foreground;
  Stream<PushUpdate> get opened;
  Future<PushUpdate?> initialMessage();
}

enum PushUpdateError { permissionDenied, changeFailed }

class PushNotificationsController extends ChangeNotifier
    with WidgetsBindingObserver {
  PushNotificationsController(this._source, {PushInboxStore? inbox})
    : _store = inbox,
      _enabled = _source.enabled;

  final PushUpdateSource _source;
  final PushInboxStore? _store;
  final _recent = <PushInboxEntry>[];
  Future<void> _disk = Future.value();
  int _openInboxes = 0;
  bool _observing = false;
  bool _started = false;
  StreamSubscription<PushUpdate>? _foreground;
  StreamSubscription<PushUpdate>? _opened;
  bool _enabled;
  bool _changing = false;
  bool _disposed = false;
  PushUpdateError? _error;

  bool get enabled => _enabled;
  bool get changing => _changing;
  PushUpdateError? get error => _error;
  List<PushUpdate> get recent =>
      List.unmodifiable(_recent.map((entry) => entry.update));
  PushUpdate? newest;
  int get unreadCount => _recent.where((entry) => entry.unread).length;

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    if (_store != null) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
      await _queueDisk(() async {
        List<PushInboxEntry> stored;
        try {
          stored = await _store.load();
        } catch (_) {
          stored = const [];
        }
        if (_disposed) return;
        for (final entry in stored) {
          if (!_contains(entry.update)) _recent.add(entry);
        }
        _trim();
        if (_openInboxes > 0 && unreadCount > 0) {
          _markRead();
          _persist();
        }
        notifyListeners();
        await _importBackground();
      });
    }
    if (_foreground != null || _disposed) return;
    _foreground = _source.foreground.listen(
      (message) => _accept(message, alert: true),
      onError: (_) {},
    );
    _opened = _source.opened.listen(_accept, onError: (_) {});
    try {
      final initial = await _source.initialMessage();
      if (initial != null) _accept(initial);
    } catch (_) {
      // Being unable to read the launch notification is not a startup error.
    }
  }

  /// Call only from an explicit user interaction in Settings.
  Future<void> setEnabled(bool value) async {
    if (_disposed || _changing || _enabled == value) return;
    _changing = true;
    _error = null;
    notifyListeners();
    try {
      if (value) {
        if (!await _source.requestPermission()) {
          _error = PushUpdateError.permissionDenied;
          return;
        }
        await _source.enable();
      } else {
        await _source.disable();
      }
      _enabled = value;
    } catch (_) {
      _error = PushUpdateError.changeFailed;
      _enabled = _source.enabled;
    } finally {
      _changing = false;
      if (!_disposed) notifyListeners();
    }
  }

  bool _contains(PushUpdate update) =>
      update.id != null && _recent.any((entry) => entry.update.id == update.id);

  void _trim() {
    if (_recent.length > 20) _recent.removeRange(20, _recent.length);
  }

  bool _insert(PushUpdate? message) {
    final update = message?.normalized;
    if (_disposed || !_enabled || update == null || _contains(update)) {
      return false;
    }
    _recent.insert(0, PushInboxEntry(update, unread: _openInboxes == 0));
    _trim();
    return true;
  }

  void _accept(PushUpdate message, {bool alert = false}) {
    if (!_insert(message)) return;
    if (alert) newest = _recent.first.update;
    notifyListeners();
    _persist();
  }

  Future<void> _queueDisk(Future<void> Function() work) {
    _disk = _disk.then((_) => work()).catchError((Object _) {});
    return _disk;
  }

  void _persist() {
    final store = _store;
    if (store != null) {
      unawaited(_queueDisk(() => store.save(List.of(_recent))));
    }
  }

  Future<void> _importBackground() async {
    final store = _store;
    if (store == null || _disposed) return;
    final pending = await store.pending();
    if (pending.isEmpty || _disposed) return;
    var changed = false;
    for (final message in pending.values) {
      if (_insert(message)) changed = true;
    }
    if (changed) notifyListeners();
    // Only delete the journal once its contents have been durably saved.
    await store.save(List.of(_recent));
    await store.acknowledge(pending.keys);
  }

  void _markRead() {
    for (var index = 0; index < _recent.length; index++) {
      final entry = _recent[index];
      if (entry.unread) {
        _recent[index] = PushInboxEntry(entry.update, unread: false);
      }
    }
  }

  void openInbox() {
    if (_disposed) return;
    _openInboxes++;
    if (unreadCount > 0) {
      _markRead();
      _persist();
      notifyListeners();
    }
    if (_store != null) unawaited(_queueDisk(_importBackground));
  }

  void closeInbox() {
    if (_openInboxes > 0) _openInboxes--;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _store != null) {
      unawaited(_queueDisk(_importBackground));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    unawaited(_foreground?.cancel());
    unawaited(_opened?.cancel());
    super.dispose();
  }
}

class EventUpdatesBell extends StatelessWidget {
  const EventUpdatesBell({
    super.key,
    required this.onPressed,
    required this.foreground,
  });

  final VoidCallback onPressed;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final count = PushNotificationsScope.of(context)?.unreadCount ?? 0;
    return Tooltip(
      message: strings.guideEventUpdates,
      excludeFromSemantics: true,
      child: Semantics(
        label: count == 0
            ? strings.guideEventUpdates
            : strings.guideUnreadPushUpdates(count),
        child: IconButton(
          onPressed: onPressed,
          style: IconButton.styleFrom(foregroundColor: foreground),
          icon: Badge(
            isLabelVisible: count > 0,
            backgroundColor: const Color(0xff9f1934),
            textColor: Colors.white,
            label: ExcludeSemantics(child: Text(count.toString())),
            child: const Icon(Icons.notifications_none_rounded),
          ),
        ),
      ),
    );
  }
}

class PushNotificationsScope
    extends InheritedNotifier<PushNotificationsController> {
  const PushNotificationsScope({
    super.key,
    required PushNotificationsController controller,
    required super.child,
  }) : super(notifier: controller);

  static PushNotificationsController? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PushNotificationsScope>()
      ?.notifier;
}

/// When Android leaves notification messages to the foreground app, a banner
/// is displayed here. The OS renders background notification payloads.
class PushNotificationsViewport extends StatefulWidget {
  const PushNotificationsViewport({super.key, required this.child});

  final Widget child;

  @override
  State<PushNotificationsViewport> createState() =>
      _PushNotificationsViewportState();
}

class _PushNotificationsViewportState extends State<PushNotificationsViewport> {
  PushUpdate? _shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final update = PushNotificationsScope.of(context)?.newest;
    if (update == null || identical(update, _shown)) return;
    _shown = update;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(update, _shown)) return;
      final title = update.title.isEmpty
          ? AppLocalizations.of(context)!.guideEventUpdates
          : update.title;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              [title, if (update.body.isNotEmpty) update.body].join('\n'),
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
            ),
            duration: const Duration(seconds: 6),
          ),
        );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
