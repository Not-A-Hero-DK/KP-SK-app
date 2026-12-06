import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/native_conference_api.dart';

/// Explicitly run this test against a local, seeded Django server:
/// flutter test tool/kp_live_smoke_test.dart
/// Provide KP_SMOKE_ADMIN_EMAIL, KP_SMOKE_PARTICIPANT_EMAIL, and
/// KP_SMOKE_PASSWORD in the process environment, never in source control.
void main() {
  final env = Platform.environment;
  final admin = env['KP_SMOKE_ADMIN_EMAIL'];
  final participant = env['KP_SMOKE_PARTICIPANT_EMAIL'];
  final password = env['KP_SMOKE_PASSWORD'];
  final origin = Uri.parse('http://localhost:8000');

  test(
    'local Django publishes the programme and scopes My KP by account',
    () async {
      final guest = NativeConferenceApi(origin, _MemorySession());
      addTearDown(guest.close);
      final public = await guest.loadProgramme();
      // ignore: avoid_print
      print('Schedule published: ${guest.schedulePublished}');
      expect(await guest.loadAccount(), isNull);
      final publicIds = public.map((entry) => entry.id).toSet();

      expect(
        public.map((entry) => entry.name),
        containsAll([
          'Designing hopeful worlds',
          'Making space for newcomers',
          'The last radio on board',
          'What should the next thirty years look like?',
        ]),
      );

      Future<MyKp> verifyRole(String email) async {
        final client = NativeConferenceApi(origin, _MemorySession());
        try {
          final signedIn = await client.signIn(email, password!);
          try {
            expect(signedIn.profile.email.toLowerCase(), email.toLowerCase());
            expect(
              (await client.loadAccount())?.profile.email,
              signedIn.profile.email,
            );
            expect(
              (await client.loadProgramme()).map((entry) => entry.id).toSet(),
              publicIds,
            );
          } finally {
            await client.signOut();
          }
          expect(await client.loadAccount(), isNull);
          return signedIn;
        } finally {
          client.close();
        }
      }

      final organiser = await verifyRole(admin!);
      final attendee = await verifyRole(participant!);
      String overview(MyKp account) =>
          'tickets=${account.tickets.length}, '
          'add-ons=${account.addons.length}, '
          'my programme=${account.programmeItems.length} '
          '(also public=${account.programmeItems.where((entry) => publicIds.contains(entry.id)).length})';
      // Report only fixture counts and product/activity labels, never profiles or credentials.
      // ignore: avoid_print
      print(
        'Public: ${public.length} items, ${public.expand((entry) => entry.sessions).length} sessions',
      );
      // ignore: avoid_print
      print('Admin: ${overview(organiser)}');
      // ignore: avoid_print
      print('Participant: ${overview(attendee)}');
      // ignore: avoid_print
      print(
        'Participant registrations: ${attendee.scheduledActivities.expand((entry) => entry.sessions).length}',
      );
      for (final entry in public) {
        for (final session in entry.sessions) {
          expect(session.end.isAfter(session.start), isTrue);
          // ignore: avoid_print
          print(
            'Public session: ${session.localStart ?? session.start} to ${session.localEnd ?? session.end}, ${session.location}',
          );
        }
      }
      // ignore: avoid_print
      print(
        'Participant book add-on: ${attendee.addons.any((item) => item.name.toLowerCase().contains('book'))}',
      );
      expect(organiser.tickets, isEmpty);
      expect(organiser.addons, isEmpty);
      expect(attendee.addons, isNotEmpty);
      expect(
        [
          ...organiser.programmeItems,
          ...attendee.programmeItems,
        ].any((entry) => publicIds.contains(entry.id)),
        isTrue,
      );
    },
    skip: admin == null || participant == null || password == null
        ? 'Set the local Django fixture credentials in the process environment.'
        : false,
  );
}

class _MemorySession implements SessionStore {
  String? _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String? cookie) async {
    _value = cookie;
  }
}
