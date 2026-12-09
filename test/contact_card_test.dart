import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/contacts/contact_card.dart';

void main() {
  test('contact QR budgeting counts encoded bytes, not characters', () {
    expect(
      fitsContactQrBudget(List.filled(contactQrByteBudget, 'a').join()),
      isTrue,
    );
    expect(
      fitsContactQrBudget(List.filled(contactQrByteBudget + 1, 'a').join()),
      isFalse,
    );
    expect(
      fitsContactQrBudget(List.filled(contactQrByteBudget, 'å').join()),
      isFalse,
    );
    final card = buildContactVCard('Astrid', {
      ContactField.other: 'Find me in the foyer',
    });
    expect(fitsContactQrBudget(card), isTrue);
  });

  test('other link or note only opens a standalone public HTTPS link', () {
    expect(
      contactActionUri(ContactField.other, 'https://example.com/kp').toString(),
      'https://example.com/kp',
    );
    expect(
      contactActionUri(ContactField.other, 'Talk to me at the book desk'),
      isNull,
    );
  });

  test('resharing is explicit and stored separately from private notes', () {
    final original = buildContactVCard('Peter', {
      ContactField.email: 'peter@example.test',
    }, allowResharing: true);
    final peter = parseContactVCard(original)!.withNote('Private follow-up');
    expect(peter.allowResharing, isTrue);
    expect(SavedContact.fromJson(peter.toJson()).allowResharing, isTrue);
    expect(
      SavedContact.fromJson({'name': 'Old', 'fields': {}}).allowResharing,
      isFalse,
    );
    final forwarded = buildContactVCard(peter.name, peter.fields);
    expect(parseContactVCard(forwarded)!.allowResharing, isFalse);
    expect(parseContactVCard(forwarded)!.fields, peter.fields);
    expect(parseContactVCard(forwarded)!.note, isEmpty);
    expect(
      parseContactVCard(
        original.replaceFirst('END:VCARD', 'X-KP-RESHARE:FALSE\r\nEND:VCARD'),
      )!.allowResharing,
      isFalse,
    );
    expect(
      parseContactVCard(
        original.replaceFirst('X-KP-RESHARE:TRUE', 'X-KP-RESHARE:yes'),
      )!.allowResharing,
      isFalse,
    );
  });

  test('all shared fields round trip through vCard and local JSON', () {
    final fields = <ContactField, String>{
      ContactField.email: 'astrid+kp@example.test',
      ContactField.phone: '+45 1234 5678',
      ContactField.discord: 'astrid.kp',
      ContactField.signal: 'https://signal.me/#eu/AbC123',
      ContactField.instagram: '@astrid.kp',
      ContactField.threads: '@astrid.kp',
      ContactField.telegram: '@astrid_kp',
      ContactField.whatsapp: '+45 2345 6789',
      ContactField.messenger: 'https://m.me/astrid.kp',
      ContactField.snapchat: 'astrid.kp',
      ContactField.slack: 'https://example.slack.com/team/U1H63D8SZ',
      ContactField.reddit: 'u/astrid_kp',
      ContactField.twitch: 'astrid_kp',
      ContactField.website: 'https://example.com/kp',
      ContactField.other: 'Ask for me at the book desk',
      ContactField.youtube: '@åstrid',
    };
    final card = buildContactVCard('Åstrid, Test; KP', fields);
    expect(card, contains(r'FN:Åstrid\, Test\; KP'));
    expect(card, contains('NOTE:Discord astrid.kp\r\n'));
    expect(card, contains('URL:https://example.com/kp\r\n'));
    expect(card, endsWith('END:VCARD\r\n'));
    final parsed = parseContactVCard(card)!;
    expect(parsed.name, 'Åstrid, Test; KP');
    expect(parsed.fields, fields);
    final persisted = SavedContact.fromJson(
      jsonDecode(jsonEncode(parsed.toJson())) as Map<String, dynamic>,
    );
    expect(persisted.toJson(), parsed.toJson());
  });

  test('older vCards and folded mainstream contacts import offline', () {
    final old = parseContactVCard('''
BEGIN:VCARD
VERSION:4.0
FN:Example
item1.EMAIL;TYPE=internet:example@sample.test
TEL;TYPE=mobile:tel:+4512345678
NOTE:Discord example
URL:https://www.instagram.com/exam
 ple?igsh=abc
URL:https://evil.example/ignored
END:VCARD
''');
    expect(old?.name, 'Example');
    expect(old?.fields, {
      ContactField.email: 'example@sample.test',
      ContactField.phone: '+4512345678',
      ContactField.discord: 'example',
      ContactField.instagram: 'https://www.instagram.com/example?igsh=abc',
    });
  });

  test(
    'non-contacts, multiple cards, and unbounded QR payloads are rejected',
    () {
      expect(parseContactVCard('https://www.youtube.com/@sample'), isNull);
      final single = buildContactVCard('Test', {});
      expect(parseContactVCard(single + single), isNull);
      expect(parseContactVCard(single.replaceFirst('FN:Test', '')), isNull);
      expect(parseContactVCard('x' * 8193), isNull);
    },
  );

  test('links use intentional platform-specific addressing only', () {
    final links = {
      ContactField.email: (
        'astrid+kp@example.test',
        'mailto:astrid+kp@example.test',
      ),
      ContactField.phone: ('+45 (12) 34-56 78', 'tel:+4512345678'),
      ContactField.discord: (
        'https://discord.com/users/123456789012345678',
        'https://discord.com/users/123456789012345678',
      ),
      ContactField.signal: (
        'https://signal.me/#eu/AbC123',
        'https://signal.me/#eu/AbC123',
      ),
      ContactField.instagram: (
        '@astrid.kp',
        'https://www.instagram.com/astrid.kp',
      ),
      ContactField.threads: (
        '@astrid.kp',
        'https://www.threads.com/@astrid.kp',
      ),
      ContactField.telegram: ('@astrid_kp', 'https://t.me/astrid_kp'),
      ContactField.website: (
        'https://example.com/kp#about',
        'https://example.com/kp#about',
      ),
      ContactField.whatsapp: ('+45 (12) 34-56 78', 'https://wa.me/4512345678'),
      ContactField.messenger: (
        'https://m.me/astrid.kp',
        'https://m.me/astrid.kp',
      ),
      ContactField.snapchat: (
        'astrid.kp',
        'https://www.snapchat.com/add/astrid.kp',
      ),
      ContactField.slack: (
        'https://example.slack.com/team/U1H63D8SZ',
        'https://example.slack.com/team/U1H63D8SZ',
      ),
      ContactField.reddit: (
        '/u/astrid_kp',
        'https://www.reddit.com/user/astrid_kp',
      ),
      ContactField.twitch: ('astrid_kp', 'https://www.twitch.tv/astrid_kp'),
      ContactField.youtube: (
        '@astrid.kp',
        'https://www.youtube.com/@astrid.kp',
      ),
    };
    for (final entry in links.entries) {
      expect(
        contactActionUri(entry.key, entry.value.$1).toString(),
        entry.value.$2,
        reason: entry.key.name,
      );
    }
    expect(
      contactActionUri(
        ContactField.messenger,
        'https://facebook.com/profile.php?id=123&ref=xyz',
      ).toString(),
      'https://www.facebook.com/profile.php?id=123',
    );
    expect(
      contactActionUri(
        ContactField.whatsapp,
        'https://wa.me/4512345678?text=Hello',
      ).toString(),
      'https://wa.me/4512345678',
    );
    expect(
      contactActionUri(ContactField.youtube, '@åstrid').toString(),
      'https://www.youtube.com/@%C3%A5strid',
    );
  });

  test('LinkedIn handles and explicit Discord IDs open canonical profiles', () {
    for (final linkedIn in [
      '@ada-kp',
      'ada-kp',
      'www.linkedin.com/in/ada-kp',
      'https://dk.linkedin.com/in/ada-kp/?trk=share',
    ]) {
      expect(
        contactActionUri(ContactField.linkedin, linkedIn).toString(),
        'https://www.linkedin.com/in/ada-kp',
        reason: linkedIn,
      );
    }
    for (final discord in [
      '123456789012345678',
      'discord.com/users/123456789012345678',
      'https://discord.com/users/123456789012345678?source=example',
    ]) {
      expect(
        contactActionUri(ContactField.discord, discord).toString(),
        'https://discord.com/users/123456789012345678',
        reason: discord,
      );
    }
  });

  test(
    'local edits survive JSON while the scanned identity stays distinct',
    () {
      final original = SavedContact('Ada', {
        ContactField.email: 'original@example.test',
      }, allowResharing: true);
      final edited = original
          .copyWith(name: 'Local alias', fields: {})
          .withNote('Private');
      final restored = SavedContact.fromJson(
        jsonDecode(jsonEncode(edited.toJson())) as Map<String, dynamic>,
      );
      expect(restored.name, 'Local alias');
      expect(restored.fields, isEmpty);
      expect(restored.note, 'Private');
      expect(restored.originalFields, original.fields);
      expect(restored.sameOriginalContact(original), isTrue);
      expect(restored.allowResharing, isTrue);
    },
  );

  test('uncertain handles and unsafe addresses remain copy-only', () {
    final cases = [
      (ContactField.discord, 'astrid.kp'),
      (ContactField.discord, '12345'),
      (
        ContactField.discord,
        'discord.com.evil.example/users/123456789012345678',
      ),
      (ContactField.linkedin, 'https://linkedin.com/in/%252fother'),
      (ContactField.linkedin, 'https://linkedin.com.evil.example/in/example'),
      (ContactField.linkedin, 'https://www.linkedin.com/company/example'),
      (ContactField.linkedin, '@..'),
      (ContactField.discord, 'https://discord.gg/example'),
      (ContactField.discord, 'https://discord.com/users/astrid.kp'),
      (ContactField.signal, 'astrid.42'),
      (ContactField.signal, 'https://signal.me/#eu/../../something'),
      (ContactField.slack, 'astrid@example.test'),
      (
        ContactField.slack,
        'https://example.slack.com.tracker.test/team/U1H63D8SZ',
      ),
      (ContactField.whatsapp, '12345678'),
      (ContactField.phone, '*#21#'),
      (ContactField.phone, '+4512345678;ext=555'),
      (ContactField.email, 'mailto:astrid@example.test?bcc=other@example.test'),
      (ContactField.email, 'astrid%0D%0A@example.test'),
      (ContactField.email, 'test@example.test,other@example.test'),
      (ContactField.instagram, 'https://instagram.com@attacker.test/astrid'),
      (ContactField.instagram, 'https://instagram.com:8443/astrid'),
      (ContactField.instagram, 'https://user@www.instagram.com/astrid'),
      (
        ContactField.messenger,
        'https://www.facebook.com/l.php?u=https://example.test',
      ),
      (
        ContactField.youtube,
        'https://www.youtube.com/redirect?q=https://example.test',
      ),
      (ContactField.youtube, 'javascript:alert(1)'),
      (ContactField.website, 'http://example.com'),
      (ContactField.website, 'https://127.0.0.1/'),
      (ContactField.website, 'https://[::1]/'),
      (ContactField.website, 'https://localhost/'),
      (ContactField.website, 'https://www.localhost/'),
      (ContactField.website, 'https://box.internal/'),
      (ContactField.website, 'https://example.com:8888/'),
      (ContactField.website, 'https://user@example.com/'),
      (ContactField.other, 'Meet by the door: https://example.com/kp'),
      (ContactField.other, 'https://localhost/kp'),
      (ContactField.telegram, 'https://t.me/share?url=https://example.com'),
      (
        ContactField.threads,
        'https://threads.com/redirect?q=https://example.com',
      ),
      (ContactField.youtube, 'test\bfoo'),
    ];
    for (final (field, value) in cases) {
      expect(contactActionUri(field, value), isNull, reason: '$field $value');
    }
  });
}
