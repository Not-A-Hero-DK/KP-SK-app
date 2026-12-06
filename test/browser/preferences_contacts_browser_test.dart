@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/contacts/contact_share_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_web.dart';
import 'package:kp_sk_app/features/settings/preferences_web.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('browser settings survive a new store', () async {
    final store = createAppPreferencesStore();
    addTearDown(() => store.write(const AppPreferences()));
    await store.write(
      const AppPreferences(themeMode: ThemeMode.dark, colourBlind: true),
    );

    final saved = await createAppPreferencesStore().read();
    expect(saved.themeMode, ThemeMode.dark);
    expect(saved.colourBlind, isTrue);
  });

  test('a contact persists on this origin and can be removed', () async {
    final store = createSavedContactsStore();
    addTearDown(() => store.write([]));
    await store.write([
      SavedContact('Ada', {ContactField.discord: 'ada_test'}),
    ]);

    final reopened = createSavedContactsStore();
    final contacts = await reopened.read();
    expect(contacts.single.name, 'Ada');
    expect(contacts.single.fields, {ContactField.discord: 'ada_test'});
    await reopened.write([]);
    expect(await store.read(), isEmpty);
  });
}
