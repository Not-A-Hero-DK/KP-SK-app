import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'app/conference_app.dart';
import 'app/kp_remote_config.dart';
import 'features/backend/create_conference_api.dart'
    if (dart.library.io) 'features/backend/create_conference_api_io.dart'
    if (dart.library.js_interop) 'features/backend/create_conference_api_web.dart';
import 'features/contacts/contact_draft.dart';
import 'features/contacts/contact_draft_io.dart'
    if (dart.library.js_interop) 'features/contacts/contact_draft_web.dart';
import 'features/contacts/saved_contacts_io.dart'
    if (dart.library.js_interop) 'features/contacts/saved_contacts_web.dart';
import 'features/notifications/firebase_push_updates.dart';
import 'features/notifications/push_notifications.dart';
import 'features/notifications/push_inbox_store.dart';
import 'features/settings/preferences_io.dart'
    if (dart.library.js_interop) 'features/settings/preferences_web.dart';
import 'features/programme/saved_activities_store_io.dart'
    if (dart.library.js_interop) 'features/programme/saved_activities_store_web.dart';
import 'features/today/today_announcement_cache_io.dart'
    if (dart.library.js_interop) 'features/today/today_announcement_cache_web.dart';
import 'features/today/today_announcements.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final newsEndpoint = todayAnnouncementsEndpoint(
    const String.fromEnvironment('KP_TODAY_NEWS_URL'),
  );
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final ios = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  if (kIsWeb || android || ios) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } on FirebaseException {
      // A Firebase failure must not block the bundled guide.
    }
  }
  final firebaseReady = Firebase.apps.isNotEmpty;
  final todayAnnouncements = firebaseReady || newsEndpoint != null
      ? TodayAnnouncementsController(
          endpoint: newsEndpoint,
          loadRemoteConfig: firebaseReady
              ? () => loadKpRemoteConfig('kp_today_announcements')
              : null,
          cache: createTodayAnnouncementCache(
            newsEndpoint ??
                Uri.https('remote-config.invalid', '/kp_today_announcements'),
          ),
          client: http.Client(),
        )
      : null;
  todayAnnouncements?.start();

  // Web push needs service-worker/VAPID setup, and iOS needs APNs.
  PushNotificationsController? pushNotifications;
  if (android && firebaseReady) {
    try {
      FirebaseMessaging.onBackgroundMessage(saveFirebaseBackgroundUpdate);
      pushNotifications = PushNotificationsController(
        FirebasePushUpdates(FirebaseMessaging.instance),
        inbox: createPushInboxStore(),
      );
      unawaited(pushNotifications.start());
      if (todayAnnouncements != null) {
        FirebaseMessaging.onMessage.listen((message) {
          if (message.data['news_id'] is String) {
            unawaited(todayAnnouncements.refresh());
          }
        });
      }
    } on FirebaseException {
      // Push is optional; the local content and Remote Config can still work.
    }
  }

  LicenseRegistry.addLicense(() async* {
    for (final (name, filename) in const [
      ('Exo 2', 'Exo2'),
      ('Crimson Pro', 'CrimsonPro'),
      ('Montserrat', 'Montserrat'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/fonts/OFL-$filename.txt'));
    }
  });
  final app = ConferenceApp(
    todayAnnouncements: todayAnnouncements,
    store: createSavedActivitiesStore(),
    backendLoader: createConferenceApi,
    preferencesStore: createAppPreferencesStore(),
    contactsStore: createSavedContactsStore(),
    contactDrafts: ContactDraftRepository(createContactDraftStore()),
  );
  runApp(
    pushNotifications == null
        ? app
        : PushNotificationsScope(controller: pushNotifications, child: app),
  );
}
