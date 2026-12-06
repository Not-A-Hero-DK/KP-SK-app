import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/account/my_kp_screen.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/conference_api.dart';
import 'package:kp_sk_app/features/contacts/contact_share_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  testWidgets('expired My KP removes private rows and shows sign-in again', (
    tester,
  ) async {
    final api = _AccountApi();
    final programme = ProgrammeController([], _Favourites(), {});
    addTearDown(programme.dispose);
    final active = ValueNotifier(true);
    addTearDown(active.dispose);

    await tester.pumpWidget(
      _app(
        ListenableBuilder(
          listenable: active,
          builder: (context, child) => MyKpScreen(
            api: api,
            edition: ConferenceEdition.kp2027,
            programme: programme,
            active: active.value,
            onSchedule: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('alex@example.test'), findsOneWidget);
    expect(find.text('Test badge'), findsOneWidget);
    expect(find.text('Your My KP session expired'), findsNothing);

    active.value = false;
    await tester.pumpAndSettle();
    api.expired = true;
    active.value = true;
    await tester.pumpAndSettle();

    expect(find.text('Your My KP session expired'), findsOneWidget);
    expect(find.text('Alex Larsen'), findsNothing);
    expect(find.text('Test badge'), findsNothing);
    expect(find.text('Sign in to My KP'), findsOneWidget);
  });

  testWidgets('unsupported backend shows one friendly My KP login message', (
    tester,
  ) async {
    final api = _AccountApi()
      ..expired = true
      ..unavailable = true;
    final programme = ProgrammeController([], _Favourites(), {});
    addTearDown(programme.dispose);
    await tester.pumpWidget(
      _app(
        MyKpScreen(
          api: api,
          edition: ConferenceEdition.kp2027,
          programme: programme,
          active: true,
          onSchedule: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'fixture@example.test');
    await tester.enterText(fields.at(1), 'fixture-password');
    final button = find.text('Sign in to My KP');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      find.text('My KP sign-in isn’t available yet. Try again later.'),
      findsOneWidget,
    );
    expect(button, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('contact editor and QR show only details chosen for sharing', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const ContactShareScreen(), dark: true));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Display name'),
      'Nordic Tester',
    );
    await tester.tap(find.widgetWithText(SwitchListTile, 'Discord'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Discord'),
      '@example',
    );
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Show QR code'),
      150,
      scrollable: list.first,
    );
    expect(find.text('Discord: @example'), findsOneWidget);
    await tester.tap(find.text('Show QR code'));
    await tester.pumpAndSettle();

    expect(find.text('Offline QR & Card'), findsOneWidget);
    expect(find.text('Discord: @example'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('Nordic Tester'), findsOneWidget);
    expect(find.textContaining('Email:'), findsNothing);
    expect(find.textContaining('Phone:'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved directory filters supported platforms on a narrow phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = _Contacts([
      SavedContact('Ada', {ContactField.email: 'ada@example.test'}),
      SavedContact('Bjørn', {ContactField.discord: '@bjorn'}),
    ]);
    await tester.pumpWidget(
      _app(SavedContactsScreen(store: store), dark: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('All (2)'), findsOneWidget);
    final discord = find.widgetWithText(ChoiceChip, 'Discord');
    await tester.ensureVisible(discord);
    await tester.pumpAndSettle();
    await tester.tap(discord);
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsNothing);
    expect(find.text('Bjørn'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Widget _app(Widget child, {bool dark = false}) => MaterialApp(
  theme: ConferenceEdition.kp2027.theme(
    dark ? Brightness.dark : Brightness.light,
  ),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SafeArea(child: child)),
);

class _AccountApi implements ConferenceApi {
  bool expired = false;
  bool unavailable = false;

  @override
  String get programmeSource => 'https://example.test';

  @override
  Future<MyKp?> loadAccount() async => expired
      ? null
      : MyKp.fromJson({
          'profile': {
            'email': 'alex@example.test',
            'first_name': 'Alex',
            'last_name': 'Larsen',
          },
          'programme_items': <Object>[],
          'tickets': [
            {'name': 'Test badge', 'participant_name': 'Alex Larsen'},
          ],
          'addons': <Object>[],
        });

  @override
  Future<MyKp> signIn(String email, String password) async {
    if (unavailable) throw const AccountApiUnavailable();
    throw UnimplementedError();
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<List<ProgrammeItem>> loadProgramme() async => [];

  @override
  void close() {}
}

class _Favourites implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => {};

  @override
  Future<void> write(Set<String> ids) async {}
}

class _Contacts implements SavedContactsStore {
  _Contacts(this.contacts);

  List<SavedContact> contacts;

  @override
  Future<List<SavedContact>> read() async => List.of(contacts);

  @override
  Future<void> write(List<SavedContact> contacts) async =>
      this.contacts = contacts;
}
