import 'package:firebase_messaging/firebase_messaging.dart';

import 'push_inbox_store.dart';
import 'push_notifications.dart';

@pragma('vm:entry-point')
Future<void> saveFirebaseBackgroundUpdate(RemoteMessage message) async {
  try {
    await saveBackgroundPush(_firebaseNotice(message));
  } catch (_) {
    // The OS notification is still available if the inbox cannot be written.
  }
}

PushUpdate _firebaseNotice(RemoteMessage message) => PushUpdate(
  id: message.messageId,
  title: message.notification?.title ?? '',
  body: message.notification?.body ?? '',
);

/// Only general, public conference announcements go to this topic. Never
/// include account details or use this as a participant-authenticated audience.
const publicEventUpdatesTopic = 'kp27-public-updates';

class FirebasePushUpdates implements PushUpdateSource {
  FirebasePushUpdates(this._messaging);

  final FirebaseMessaging _messaging;

  @override
  bool get enabled => _messaging.isAutoInitEnabled;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission(badge: false);
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<void> enable() async {
    // The automatic registration setting persists across launches. We change
    // it only once this user has explicitly enabled public announcements.
    await _messaging.register();
    try {
      await _messaging.subscribeToTopic(publicEventUpdatesTopic);
      await _messaging.setAutoInitEnabled(true);
    } catch (_) {
      await _messaging.unregister();
      rethrow;
    }
  }

  @override
  Future<void> disable() async {
    await _messaging.unsubscribeFromTopic(publicEventUpdatesTopic);
    await _messaging.setAutoInitEnabled(false);
    // The app never reads or sends an installation ID to My KP.
    // Unregister it too, so direct test sends also stop after opt-out.
    await _messaging.unregister();
  }

  @override
  Stream<PushUpdate> get foreground =>
      FirebaseMessaging.onMessage.map(_firebaseNotice);

  @override
  Stream<PushUpdate> get opened =>
      FirebaseMessaging.onMessageOpenedApp.map(_firebaseNotice);

  @override
  Future<PushUpdate?> initialMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : _firebaseNotice(message);
  }
}
