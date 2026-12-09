import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/contacts/contact_card.dart'
    show SavedContact, contactActionUri;
import 'package:kp_sk_app/features/contacts/contact_share_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';

void main() {
  test('LinkedIn profile round-trips and opens only a person profile', () {
    const profile = 'https://linkedin.com/in/ada-test?trk=share';
    final card = buildContactVCard('Ada', {ContactField.linkedin: profile});
    final parsed = parseContactVCard(card)!;
    final restored = SavedContact.fromJson(parsed.toJson());
    expect(restored.fields[ContactField.linkedin], profile);
    expect(
      contactActionUri(ContactField.linkedin, profile).toString(),
      'https://www.linkedin.com/in/ada-test',
    );
    expect(
      contactActionUri(
        ContactField.linkedin,
        'https://linkedin.com/company/demo',
      ),
      isNull,
    );
    expect(
      contactActionUri(
        ContactField.linkedin,
        'https://linkedin.com.example/in/demo',
      ),
      isNull,
    );
  });

  test(
    'contact import requires one card and restores only supported fields',
    () {
      final card = buildContactVCard('Ada, Test', {
        ContactField.discord: 'sample',
        ContactField.email: 'ada@example.test',
      });
      final parsed = parseContactVCard(card)!;
      expect(parsed.name, 'Ada, Test');
      expect(parsed.fields, {
        ContactField.discord: 'sample',
        ContactField.email: 'ada@example.test',
      });
      expect(parseContactVCard(card + card), isNull);
      expect(parseContactVCard(''), isNull);
    },
  );

  test(
    'QR payload contains only the supplied fields and escapes vCard syntax',
    () {
      final card = buildContactVCard('Test, Ada', {
        ContactField.discord: 'sample\nTEL:555',
      });
      expect(card, contains(r'FN:Test\, Ada'));
      expect(card, contains(r'NOTE:Discord sample\nTEL:555'));
      expect(card, isNot(contains('\r\nTEL:')));
      expect(card, isNot(contains('\r\nEMAIL:')));
      expect(card, endsWith('END:VCARD\r\n'));
    },
  );
}
