import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/app/edition.dart';
import 'package:kp_sk_app/features/account/my_kp_screen.dart';
import 'package:kp_sk_app/features/backend/api_models.dart';
import 'package:kp_sk_app/features/backend/conference_api.dart';
import 'package:kp_sk_app/features/contacts/contact_share_screen.dart';
import 'package:kp_sk_app/features/contacts/saved_contacts_screen.dart';
import 'package:kp_sk_app/features/programme/programme.dart';
import 'package:kp_sk_app/l10n/conference_localizations.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  testWidgets('a failed account refresh keeps account content and can retry', (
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
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Test badge'), findsOneWidget);

    api.loadFailure = TimeoutException('Internal test detail');
    active.value = false;
    await tester.pumpAndSettle();
    active.value = true;
    await tester.pumpAndSettle();
    expect(find.text('Test badge'), findsOneWidget);
    expect(find.text('The request took too long. Try again.'), findsOneWidget);
    expect(
      find.text('Showing the last account details loaded.'),
      findsOneWidget,
    );
    expect(find.textContaining('Internal test detail'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);

    api.loadFailure = null;
    final retry = find.widgetWithText(TextButton, 'Try again');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('Test badge'), findsOneWidget);
    expect(find.text('Showing the last account details loaded.'), findsNothing);
  });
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
    expect(find.byKey(const Key('my-kp-sign-in')), findsOneWidget);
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
        ),
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'fixture@example.test');
    await tester.enterText(fields.at(1), 'fixture-password');
    final button = find.byKey(const Key('my-kp-sign-in'));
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

  testWidgets('My KP validates emails and sends emoji passwords unchanged', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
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
        ),
      ),
    );
    await tester.pumpAndSettle();
    final footer = find.byKey(const Key('my-kp-browser-website'));
    expect(tester.getBottomLeft(footer).dy, lessThanOrEqualTo(772));

    final email = find.byType(TextFormField).at(0);
    final password = find.byType(TextFormField).at(1);
    final submit = find.byKey(const Key('my-kp-sign-in'));
    String value(Finder field) => tester
        .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        )
        .controller
        .text;

    await tester.enterText(email, '🙂');
    expect(value(email), isEmpty);
    await tester.enterText(email, 'person@-example.test');
    await tester.enterText(password, '🔐');
    expect(value(password), '🔐');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(api.signInAttempts, isEmpty);

    await tester.enterText(email, 'Person+KP@example.test');
    const exactPassword = ' æØ7#©! 👩‍💻🇩🇰7️⃣❤️ ';
    await tester.enterText(password, exactPassword);
    expect(value(password), exactPassword);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(api.signInAttempts, [('Person+KP@example.test', exactPassword)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'signed-out My KP keeps sign-in accessible without a schedule shortcut',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final api = _AccountApi()..expired = true;
      final programme = ProgrammeController([], _Favourites(), {});
      addTearDown(programme.dispose);
      await tester.pumpWidget(
        _app(
          MyKpScreen(
            api: api,
            edition: ConferenceEdition.kp2027,
            programme: programme,
            active: true,
          ),
          dark: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('My Schedule (0 saved)'), findsNothing);
      expect(find.text('Last updated'), findsNothing);
      expect(find.byTooltip('Refresh My KP'), findsNothing);
      expect(
        find.text(
          'Use the same email address and password you use to sign in to My KP.',
        ),
        findsOneWidget,
      );
      final passwordVisibility = find.byTooltip('Show password');
      await tester.scrollUntilVisible(
        passwordVisibility,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<EditableText>(find.byType(EditableText))
            .last
            .obscureText,
        isTrue,
      );
      await tester.tap(passwordVisibility);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide password'), findsOneWidget);
      expect(
        tester
            .widgetList<EditableText>(find.byType(EditableText))
            .last
            .obscureText,
        isFalse,
      );
      await tester.ensureVisible(find.byKey(const Key('my-kp-sign-in')));
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      final opened = <String>[];
      messenger.setMockMethodCallHandler(launcher, (call) async {
        expect(call.method, 'launch');
        expect(call.arguments['useWebView'], isFalse);
        opened.add(call.arguments['url'] as String);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
      final browser = find.text('Open MyKP Website');
      await tester.ensureVisible(browser);
      await tester.tap(browser);
      await tester.pumpAndSettle();
      final reset = find.byKey(const Key('my-kp-password-reset'));
      await tester.ensureVisible(reset);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(opened, [
        'https://mykp.knudepunkt27.dk/accounts/login/',
        'https://mykp.knudepunkt27.dk/accounts/password_reset/',
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Danish login remains usable above a keyboard at 200% text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.view.viewInsets = const FakeViewPadding(bottom: 335);
    addTearDown(tester.view.resetViewInsets);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final programme = ProgrammeController([], _Favourites(), {});
    addTearDown(programme.dispose);
    await tester.pumpWidget(
      _app(
        MyKpScreen(
          api: _AccountApi()..expired = true,
          edition: ConferenceEdition.kp2027,
          programme: programme,
          active: true,
        ),
        dark: true,
        locale: const Locale('da'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Log ind p\u00e5 MyKP'), findsOneWidget);
    expect(find.text('Glemt adgangskoden?'), findsOneWidget);

    for (final key in [
      'my-kp-password-reset',
      'my-kp-sign-in',
      'my-kp-browser-website',
    ]) {
      final action = find.byKey(Key(key));
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('purchase titles get a full line above right-aligned status', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _AccountApi()..longPurchases = true;
    final programme = ProgrammeController([], _Favourites(), {});
    addTearDown(programme.dispose);
    await tester.pumpWidget(
      _app(
        MyKpScreen(
          api: api,
          edition: ConferenceEdition.kp2027,
          programme: programme,
          active: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Last updated'), findsOneWidget);
    expect(find.byTooltip('Refresh My KP'), findsOneWidget);
    final ticket = find.text('Standard Ticket 1 of 3 with a very long name');
    final addon = find.text('Conference book');
    for (final (title, state) in [(ticket, 'Paid'), (addon, 'Unassigned')]) {
      final tag = find.text(state);
      final text = tester.widget<Text>(title);
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(text.semanticsLabel, text.data);
      expect(tester.getRect(title).width, greaterThan(250));
      expect(
        tester.getTopLeft(tag).dy,
        greaterThan(tester.getTopLeft(title).dy),
      );
      expect(tester.getCenter(tag).dx, greaterThan(tester.getCenter(title).dx));
    }
    expect(find.text('My Schedule (0 saved)'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('contact editor and QR show only details chosen for sharing', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const ContactShareScreen(), dark: true));
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    final name = find.widgetWithText(TextFormField, 'Name to display');
    await tester.scrollUntilVisible(name, 100, scrollable: list.first);
    await tester.enterText(name, 'Nordic Tester');
    final editEmail = find.byKey(const Key('edit-contact-value-email'));
    await tester.scrollUntilVisible(editEmail, 100, scrollable: list.first);
    await tester.tap(editEmail);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('edit-share-field-email')),
      'local@example.test',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Switch>(find.byKey(const Key('share-field-email'))).value,
      isFalse,
    );
    final messaging = find.text('Messaging apps');
    await tester.scrollUntilVisible(messaging, 100, scrollable: list.first);
    expect(find.byKey(const Key('share-field-discord')), findsNothing);
    await tester.tap(messaging);
    await tester.pumpAndSettle();
    final discord = find.byKey(const Key('share-field-discord'));
    await tester.scrollUntilVisible(discord, 100, scrollable: list.first);
    await tester.tap(discord);
    await tester.pumpAndSettle();
    final discordField = find.byKey(const Key('edit-share-field-discord'));
    await tester.enterText(discordField, '@example');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(discordField, findsNothing);
    expect(tester.widget<Switch>(discord).value, isTrue);
    expect(find.text('@example'), findsOneWidget);
    await tester.tap(discord);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(discord).value, isFalse);
    await tester.tap(discord);
    await tester.pumpAndSettle();
    expect(discordField, findsNothing);
    expect(tester.widget<Switch>(discord).value, isTrue);
    await tester.tap(find.byKey(const Key('edit-contact-value-discord')));
    await tester.pumpAndSettle();
    await tester.enterText(discordField, '@unsaved');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('@example'), findsOneWidget);
    expect(find.text('@unsaved'), findsNothing);
    final allow = find.byKey(const Key('allow-contact-resharing'));
    await tester.scrollUntilVisible(allow, -100, scrollable: list.first);
    expect(tester.widget<SwitchListTile>(allow).value, isFalse);
    await tester.tap(allow);
    await tester.pumpAndSettle();
    final preview = find.byKey(const Key('contact-share-qr-preview'));
    await tester.scrollUntilVisible(
      preview.hitTestable(),
      -150,
      scrollable: list.first,
    );
    expect(find.text('Show QR code'), findsNothing);
    expect(find.textContaining('Enter a name and choose'), findsNothing);
    await tester.tap(preview);
    await tester.pumpAndSettle();

    expect(find.text('Offline QR & Card'), findsOneWidget);
    expect(find.text('Recipient sees'), findsNothing);
    expect(find.text('Discord: @example'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('Nordic Tester'), findsOneWidget);
    expect(find.textContaining('Email:'), findsNothing);
    expect(find.textContaining('Phone:'), findsNothing);
    expect(
      parseContactVCard(await _copyQrCard(tester))!.allowResharing,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('oversized contact QR is blocked without losing values', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const ContactShareScreen()));
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    final name = find.widgetWithText(TextFormField, 'Name to display');
    await tester.scrollUntilVisible(name, 100, scrollable: list.first);
    await tester.enterText(name, List.filled(80, 'a').join());
    for (final field in ['email', 'phone', 'discord']) {
      if (field == 'discord') {
        final messaging = find.text('Messaging apps');
        await tester.scrollUntilVisible(messaging, 100, scrollable: list.first);
        await tester.tap(messaging);
        await tester.pumpAndSettle();
      }
      final toggle = find.byKey(Key('share-field-$field'));
      await tester.scrollUntilVisible(toggle, 100, scrollable: list.first);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(Key('edit-share-field-$field')),
        List.filled(180, 'x').join(),
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }
    final showQr = find.byKey(const Key('contact-share-qr-preview'));
    await tester.scrollUntilVisible(showQr, -150, scrollable: list.first);
    expect(tester.widget<InkWell>(showQr).onTap, isNull);
    expect(find.byType(QrImageView), findsNothing);
    expect(
      find.text(
        'This QR is too crowded. Shorten a value or switch off a field.',
      ),
      findsOneWidget,
    );
    final discord = find.byKey(const Key('share-field-discord'));
    await tester.scrollUntilVisible(
      discord.hitTestable(),
      100,
      scrollable: list.first,
    );
    await tester.tap(discord);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(discord).value, isFalse);
    await tester.scrollUntilVisible(showQr, -150, scrollable: list.first);
    expect(tester.widget<InkWell>(showQr).onTap, isNotNull);
  });

  testWidgets('contact search matches a handle on a narrow phone', (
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
    expect(find.text('Scan QR code'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '@bjorn');
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsNothing);
    expect(find.text('Bjørn'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scanning saves locally, deduplicates and never opens a link', (
    tester,
  ) async {
    final store = _Contacts([]);
    final opened = <Uri>[];
    var payload = 'https://example.test/not-a-contact';
    await tester.pumpWidget(
      _app(
        SavedContactsScreen(
          store: store,
          scan: (_) async => payload,
          openLink: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final scan = find.text('Scan QR code');
    await tester.tap(scan);
    await tester.pumpAndSettle();
    expect(store.contacts, isEmpty);
    expect(opened, isEmpty);

    payload = buildContactVCard('Ada', {
      ContactField.email: 'ada@example.test',
      ContactField.phone: '+4512345678',
      ContactField.discord: 'ada_knudepunkt',
    });
    await tester.tap(scan);
    await tester.pumpAndSettle();
    expect(store.contacts.single.name, 'Ada');
    expect(find.text('Scan successful'), findsOneWidget);
    expect(find.text('Saved Ada to your contacts.'), findsOneWidget);
    expect(find.text('Share contact'), findsNothing);
    expect(opened, isEmpty);
    expect(find.text('ada_knudepunkt'), findsOneWidget);
    expect(find.textContaining('Add by Username'), findsOneWidget);
    await tester.tap(find.text('ada@example.test'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+4512345678'));
    await tester.pumpAndSettle();
    expect(opened.map((uri) => uri.toString()), [
      'mailto:ada@example.test',
      'tel:+4512345678',
    ]);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(scan);
    await tester.pumpAndSettle();
    expect(store.contacts, hasLength(1));

    await tester.tap(find.byTooltip('Remove saved contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove saved contact'));
    await tester.pumpAndSettle();
    expect(store.contacts, isEmpty);
  });

  testWidgets(
    'private notes save after scanning, survive reopening and clear',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = _Contacts([]);
      final payload = buildContactVCard('Ada', {
        ContactField.discord: 'ada_kp',
      });
      Widget screen() => _app(
        SavedContactsScreen(store: store, scan: (_) async => payload),
        dark: true,
      );
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tap(find.text('Scan QR code'));
      expect(find.text('Add note'), findsOneWidget);
      expect(store.contacts.single.note, isEmpty);
      await tap(find.text('Add note'));
      final noteField = find.byKey(const Key('private-contact-note-field'));
      const note = 'Met during the writing workshop.\nSend the link later.';
      await tester.enterText(noteField, note);
      await tap(find.text('Save note'));
      expect(store.contacts.single.note, note);
      expect(find.text(note), findsOneWidget);
      expect(
        buildContactVCard(
          store.contacts.single.name,
          store.contacts.single.fields,
        ),
        isNot(contains('writing workshop')),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      store.contacts = [
        for (final saved in store.contacts)
          SavedContact.fromJson(saved.toJson()),
      ];
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tap(find.text('Ada'));
      expect(find.text(note), findsOneWidget);
      await tap(find.text('Edit note'));
      await tester.enterText(noteField, 'Discard this.');
      await tap(find.text('Cancel'));
      expect(find.text(note), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(find.text('Scan QR code'));
      expect(store.contacts, hasLength(1));
      expect(find.text(note), findsOneWidget);
      await tap(find.text('Edit note'));
      await tester.enterText(noteField, '');
      await tap(find.text('Save note'));
      expect(store.contacts.single.note, isEmpty);
      expect(find.text('Add note'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'opt-in forwarding defaults off and never shares the private note',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final peter = SavedContact(
        'Peter',
        {
          ContactField.email: 'peter@example.test',
          ContactField.phone: '+4500000123',
          ContactField.discord: 'peter_demo',
          ContactField.website:
              'https://example.test/a-long-conference-profile',
        },
        note: 'Private follow-up',
        allowResharing: true,
      );
      final store = _Contacts([peter]);
      var payload = '';
      await tester.pumpWidget(
        _app(SavedContactsScreen(store: store, scan: (_) async => payload)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Peter'));
      await tester.pumpAndSettle();
      expect(find.text('This contact allowed re-sharing.'), findsOneWidget);
      await tester.tap(find.text('Share contact'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      final qr = find.byType(QrImageView);
      final further = find.byKey(const Key('allow-further-contact-sharing'));
      final preview = find.text('Peter');
      expect(find.text('Recipient sees'), findsNothing);
      expect(find.text('Copy contact card'), findsNothing);
      expect(further.hitTestable(), findsOneWidget);
      expect(preview.hitTestable(), findsOneWidget);
      expect(
        find
            .textContaining(
              'https://example.test/a-long-conference-profile',
              findRichText: true,
            )
            .hitTestable(),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(qr).dy,
        lessThan(tester.getTopLeft(further).dy),
      );
      expect(
        tester.getBottomLeft(further).dy,
        lessThan(tester.getTopLeft(preview).dy),
      );
      expect(tester.getSize(qr).width, closeTo(212, 1));
      payload = tester
          .widget<ContactQrDisplay>(find.byType(ContactQrDisplay))
          .data!;
      final forwarded = parseContactVCard(payload)!;
      expect(forwarded.name, peter.name);
      expect(forwarded.fields, peter.fields);
      expect(forwarded.allowResharing, isFalse);
      expect(payload, isNot(contains('Private follow-up')));
      await tester.tap(further);
      await tester.pumpAndSettle();
      expect(
        parseContactVCard(
          tester.widget<ContactQrDisplay>(find.byType(ContactQrDisplay)).data!,
        )!.allowResharing,
        isTrue,
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan QR code'));
      await tester.pumpAndSettle();
      expect(find.text('Scan successful'), findsOneWidget);
      expect(find.text('Share contact'), findsNothing);
      expect(store.contacts.single.note, peter.note);
      expect(store.contacts.single.allowResharing, isFalse);
    },
  );

  testWidgets('edits are local, searchable and excluded from forwarding', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final originalFields = {
      ContactField.email: 'ada@example.test',
      ContactField.discord: 'https://discord.com/users/123456789012345678',
      ContactField.linkedin: '@ada-kp',
    };
    final payload = buildContactVCard(
      'Ada',
      originalFields,
      allowResharing: true,
    );
    final store = _Contacts([]);
    final opened = <Uri>[];
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> edit(Finder action, String key, String value) async {
      await tap(action);
      await tester.enterText(find.byKey(ValueKey(key)), value);
      await tap(find.text('Save'));
    }

    await tester.pumpWidget(
      _app(
        SavedContactsScreen(
          store: store,
          scan: (_) async => payload,
          openLink: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final scan = find.text('Scan QR code');
    await tap(scan);
    expect(find.text('Scan successful'), findsOneWidget);
    expect(find.text('Add note').hitTestable(), findsOneWidget);
    expect(opened, isEmpty);
    await tap(find.text('@ada-kp'));
    await tap(find.text(originalFields[ContactField.discord]!));
    expect(opened.map((uri) => uri.toString()), [
      'https://www.linkedin.com/in/ada-kp',
      'https://discord.com/users/123456789012345678',
    ]);

    await edit(
      find.byKey(const Key('edit-saved-contact-email')),
      'edit-saved-field-email',
      'private@example.test',
    );
    await edit(
      find.byKey(const Key('edit-contact-name')),
      'edit-saved-contact-name',
      'Ada from KP',
    );
    await tap(find.byKey(const Key('add-saved-contact-detail')));
    await tap(find.text('Phone'));
    await tester.enterText(
      find.byKey(const Key('edit-saved-field-phone')),
      '+4512345678',
    );
    await tap(find.text('Save'));

    expect(store.contacts.single.name, 'Ada from KP');
    expect(
      store.contacts.single.fields[ContactField.email],
      'private@example.test',
    );
    expect(store.contacts.single.fields[ContactField.phone], '+4512345678');
    await tap(find.text('Share contact'));
    final qr = tester
        .widget<ContactQrDisplay>(find.byType(ContactQrDisplay))
        .data!;
    final forwarded = parseContactVCard(qr)!;
    expect(forwarded.name, 'Ada');
    expect(forwarded.fields, originalFields);
    expect(qr, isNot(contains('private@example.test')));
    expect(qr, isNot(contains('+4512345678')));

    await tap(find.byType(CloseButton));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'private@example.test');
    await tester.pumpAndSettle();
    expect(find.text('Ada from KP'), findsOneWidget);
    await tap(scan);
    expect(store.contacts, hasLength(1));
    expect(
      store.contacts.single.fields[ContactField.email],
      'private@example.test',
    );
    expect(store.contacts.single.name, 'Ada from KP');
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved directory stays readable and centered on a wide screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _Contacts([
      SavedContact('Ada', {ContactField.email: 'ada@example.test'}),
    ]);
    await tester.pumpWidget(_app(SavedContactsScreen(store: store)));
    await tester.pumpAndSettle();

    final search = tester.getRect(find.byType(TextField));
    final directory = tester.getRect(find.byType(Card).last);
    expect(search.width, lessThanOrEqualTo(650));
    expect(directory.width, lessThanOrEqualTo(650));
    expect(search.center.dx, closeTo(720, 1));
    expect(directory.center.dx, closeTo(720, 1));
    expect(find.text('Ada'), findsOneWidget);
  });
}

Future<String> _copyQrCard(WidgetTester tester) async {
  String? copied;
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      copied = (call.arguments as Map)['text'] as String;
    }
    return null;
  });
  try {
    final copy = find.text('Copy contact card');
    await tester.scrollUntilVisible(copy, 150);
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    return copied!;
  } finally {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  }
}

Widget _app(Widget child, {bool dark = false, Locale? locale}) => MaterialApp(
  locale: locale,
  theme: ConferenceEdition.kp2027.theme(
    dark ? Brightness.dark : Brightness.light,
  ),
  localizationsDelegates: conferenceLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SafeArea(child: child)),
);

class _AccountApi implements ConferenceApi {
  bool expired = false;
  bool unavailable = false;
  Object? loadFailure;
  final signInAttempts = <(String, String)>[];
  bool longPurchases = false;

  @override
  String get programmeSource => 'https://example.test';

  @override
  Future<MyKp?> loadAccount() async {
    if (loadFailure case final failure?) throw failure;
    if (expired) return null;
    return MyKp.fromJson({
      'profile': {
        'email': 'alex@example.test',
        'first_name': 'Alex',
        'last_name': 'Larsen',
      },
      'programme_items': <Object>[],
      'tickets': [
        {
          'name': longPurchases
              ? 'Standard Ticket 1 of 3 with a very long name'
              : 'Test badge',
          'participant_name': 'Alex Larsen',
        },
      ],
      'addons': [
        if (longPurchases) {'name': 'Conference book'},
      ],
    });
  }

  @override
  Future<MyKp> signIn(String email, String password) async {
    signInAttempts.add((email, password));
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
