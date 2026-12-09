import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/conference_app.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/contacts/contact_draft.dart';
import 'package:kp_sk_app/features/contacts/contact_share_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/programme/programme.dart'
    show SavedActivitiesStore;
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  test(
    'contact draft stores hidden details without putting them in its QR',
    () {
      final stored = ContactDraft.fromJson(
        ContactDraft(
          name: 'Nordic Tester',
          fields: {
            ContactField.discord: '@nordic',
            ContactField.email: 'not-shared@example.test',
          },
          selected: {ContactField.discord, ContactField.phone},
          allowResharing: true,
        ).toJson(),
      );
      expect(stored.fields[ContactField.email], 'not-shared@example.test');
      expect(stored.selected, {ContactField.discord});
      expect(stored.allowResharing, isTrue);
      final card = parseContactVCard(stored.vCard!)!;
      expect(card.fields, {ContactField.discord: '@nordic'});
      expect(card.allowResharing, isTrue);
    },
  );

  testWidgets('contact settings reload and Contacts opens the focused QR', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _DraftStore();
    await tester.pumpWidget(
      _app(ContactShareScreen(drafts: ContactDraftRepository(store))),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Name to display'),
      'Nordic Tester',
    );
    await tester.tap(find.byKey(const Key('share-field-email')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('edit-share-field-email')),
      'nordic@example.test',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('allow-contact-resharing')));
    await tester.pumpAndSettle();

    // Recreate both the widget and the repository, as on a fresh app launch.
    await tester.pumpWidget(const SizedBox.shrink());
    final restored = ContactDraftRepository(store);
    await tester.pumpWidget(_app(ContactShareScreen(drafts: restored)));
    await tester.pumpAndSettle();
    expect(find.text('Nordic Tester'), findsWidgets);
    expect(find.text('nordic@example.test'), findsOneWidget);
    expect(
      tester.widget<Switch>(find.byKey(const Key('share-field-email'))).value,
      isTrue,
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('allow-contact-resharing')),
          )
          .value,
      isTrue,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      ConferenceApp(
        store: _Favourites(),
        contactsStore: _Contacts(),
        contactDrafts: restored,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contacts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show my QR code'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactShareScreen), findsNothing);
    expect(find.text('Offline QR & Card'), findsOneWidget);
    final qr = tester.widget<ContactQrDisplay>(find.byType(ContactQrDisplay));
    final contact = parseContactVCard(qr.data!)!;
    expect(contact.name, 'Nordic Tester');
    expect(contact.fields[ContactField.email], 'nordic@example.test');
    expect(contact.allowResharing, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Contacts QR shortcut opens setup for the first contact card', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        SavedContactsScreen(
          store: _Contacts(),
          drafts: ContactDraftRepository(_DraftStore()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contacts-show-my-qr')));
    await tester.pumpAndSettle();
    expect(find.byType(ContactShareScreen), findsOneWidget);
    expect(
      find.widgetWithText(TextFormField, 'Name to display'),
      findsOneWidget,
    );
    expect(find.byType(QrImageView), findsNothing);
  });
}

Widget _app(Widget home) => MaterialApp(
  theme: ConferenceEdition.kp2027.theme(Brightness.light),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: home,
);

class _DraftStore implements ContactDraftStore {
  Map<String, dynamic>? value;

  @override
  Future<ContactDraft> read() async => ContactDraft.fromJson(value ?? {});

  @override
  Future<void> write(ContactDraft value) async => this.value = value.toJson();
}

class _Contacts implements SavedContactsStore {
  @override
  Future<List<SavedContact>> read() async => [];
  @override
  Future<void> write(List<SavedContact> contacts) async {}
}

class _Favourites implements SavedActivitiesStore {
  @override
  Future<Set<String>> read() async => <String>{};

  @override
  Future<void> write(Set<String> saved) async {}
}
