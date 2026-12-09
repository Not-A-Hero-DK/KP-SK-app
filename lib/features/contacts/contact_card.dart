import 'dart:convert';

// Conservative density budget for a phone-sized, offline contact QR.
// Count the final vCard bytes including property names and escaped Unicode.
const contactQrByteBudget = 650;
bool fitsContactQrBudget(String vCard) =>
    utf8.encode(vCard).length <= contactQrByteBudget;

enum ContactField {
  email,
  phone,
  discord,
  signal,
  instagram,
  threads,
  telegram,
  whatsapp,
  messenger,
  snapchat,
  slack,
  reddit,
  website,
  twitch,
  youtube,
  other,
  linkedin,
}

class SavedContact {
  SavedContact(
    String name,
    Map<ContactField, String> fields, {
    String note = '',
    this.allowResharing = false,
    String? originalName,
    Map<ContactField, String>? originalFields,
  }) : name = name.trim(),
       fields = Map.unmodifiable(fields),
       originalName = (originalName ?? name).trim(),
       originalFields = Map.unmodifiable(originalFields ?? fields),
       note = note.trim();

  factory SavedContact.fromJson(Map<String, dynamic> data) => SavedContact(
    data['name'] as String,
    _readFields(data['fields']),
    note: data['note'] is String ? data['note'] as String : '',
    allowResharing: data['allowResharing'] == true,
    originalName: data['originalName'] is String
        ? data['originalName'] as String
        : null,
    originalFields: data['originalFields'] is Map
        ? _readFields(data['originalFields'])
        : null,
  );

  static Map<ContactField, String> _readFields(dynamic fields) => {
    if (fields is Map)
      for (final field in ContactField.values)
        if (fields[field.name] case final String value) field: value,
  };

  static bool _sameFields(
    Map<ContactField, String> a,
    Map<ContactField, String> b,
  ) => a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  final String name;
  final Map<ContactField, String> fields;

  // Preserve the scanned identity for deduplication and consent. Local edits
  // are for the recipient and never replace the sender's values in a new QR.
  final String originalName;
  final Map<ContactField, String> originalFields;
  final String note;
  final bool allowResharing;

  bool sameOriginalContact(SavedContact other) =>
      originalName == other.originalName &&
      _sameFields(originalFields, other.originalFields);

  SavedContact withNote(String value) => copyWith(note: value);

  SavedContact copyWith({
    String? name,
    Map<ContactField, String>? fields,
    String? note,
    bool? allowResharing,
  }) => SavedContact(
    name ?? this.name,
    fields ?? this.fields,
    note: note ?? this.note,
    allowResharing: allowResharing ?? this.allowResharing,
    originalName: originalName,
    originalFields: originalFields,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    if (note.isNotEmpty) 'note': note,
    if (allowResharing) 'allowResharing': true,
    'fields': {for (final entry in fields.entries) entry.key.name: entry.value},
    if (originalName != name) 'originalName': originalName,
    if (!_sameFields(originalFields, fields))
      'originalFields': {
        for (final entry in originalFields.entries) entry.key.name: entry.value,
      },
  };
}

abstract interface class SavedContactsStore {
  Future<List<SavedContact>> read();
  Future<void> write(List<SavedContact> contacts);
}

String _property(ContactField field) => 'X-KP-${field.name.toUpperCase()}';

const _resharingProperty = 'X-KP-RESHARE';

String buildContactVCard(
  String name,
  Map<ContactField, String> visibleFields, {
  bool allowResharing = false,
}) {
  String escape(String text) => text
      .trim()
      .replaceAll(r'\', r'\\')
      .replaceAll(RegExp(r'\r\n|\r|\n'), r'\n')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,');

  return [
    'BEGIN:VCARD',
    'VERSION:3.0',
    'N:${escape(name)};;;;',
    'FN:${escape(name)}',
    if (visibleFields[ContactField.email] case final email?)
      'EMAIL:${escape(email)}',
    if (visibleFields[ContactField.phone] case final phone?)
      'TEL:${escape(phone)}',
    if (visibleFields[ContactField.discord] case final discord?)
      'NOTE:Discord ${escape(discord)}',
    for (final field in ContactField.values.skip(3))
      if (visibleFields[field] case final value?)
        field == ContactField.website && contactActionUri(field, value) != null
            ? 'URL:${escape(value)}'
            : '${_property(field)}:${escape(value)}',
    if (allowResharing) 'X-KP-RESHARE:TRUE',
    'END:VCARD',
    '',
  ].join('\r\n');
}

final _platformProperties = {
  for (final field in ContactField.values.skip(2)) _property(field): field,
};
final _control = RegExp(r'[\x00-\x1f\x7f]');
final _email = RegExp(
  r"^[A-Za-z0-9.!#$&'*+\/=^_\x60{|}~-]+@"
  r"[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?"
  r"(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+$",
);
final _phoneCharacters = RegExp(r'^\+?[0-9() .-]+$');
final _phoneDigits = RegExp(r'^\+?[0-9]{3,15}$');
final _international = RegExp(r'^\+[1-9][0-9]{6,14}$');
final _discordUser = RegExp(r'^[0-9]{17,20}$');
final _linkedinHost = RegExp(r'^(?:(?:www|[a-z]{2})\.)?linkedin\.com$');
final _linkedinSlug = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{0,99}$');
final _opaqueToken = RegExp(r'^[A-Za-z0-9_-]+$');
final _telegramHandle = RegExp(r'^[A-Za-z][A-Za-z0-9_]{3,31}$');
final _publicDomain = RegExp(
  r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+(?:[a-z]{2,63}|xn--[a-z0-9-]{1,59})$',
);
const _localDomains = {
  'local',
  'localhost',
  'lan',
  'internal',
  'home',
  'example',
  'invalid',
  'test',
  'onion',
  'arpa',
};
const _telegramRoutes = {
  'addlist',
  'addstickers',
  'addemoji',
  'addtheme',
  'boost',
  'confirmphone',
  'contact',
  'giftcode',
  'invoice',
  'joinchat',
  'login',
  'proxy',
  'setlanguage',
  'share',
  'socks',
  'web',
};

SavedContact? parseContactVCard(String text) {
  if (text.length > 8192) return null;
  final lines = text
      .trim()
      .replaceAll(RegExp(r'\r\n|\r'), '\n')
      .replaceAll(RegExp(r'\n[ \t]'), '')
      .split('\n');
  if (lines.length < 3 ||
      lines.first.trim().toUpperCase() != 'BEGIN:VCARD' ||
      lines.last.trim().toUpperCase() != 'END:VCARD' ||
      lines.skip(1).take(lines.length - 2).any((line) {
        final marker = line.trim().toUpperCase();
        return marker == 'BEGIN:VCARD' || marker == 'END:VCARD';
      })) {
    return null;
  }
  String unescape(String value) => value
      .replaceAllMapped(
        RegExp(r'\\([nN\\,;])'),
        (match) => match[1]!.toLowerCase() == 'n' ? ' ' : match[1]!,
      )
      .trim();
  String? name;
  var permissionCount = 0;
  var permissionGranted = false;
  final fields = <ContactField, String>{};
  for (final line in lines.skip(1).take(lines.length - 2)) {
    final separator = line.indexOf(':');
    if (separator <= 0) continue;
    final descriptor = line.substring(0, separator).toUpperCase();
    final key = descriptor.split(';').first.split('.').last;
    if (key == _resharingProperty) {
      permissionCount++;
      permissionGranted =
          descriptor == _resharingProperty &&
          line.substring(separator + 1).trim().toUpperCase() == 'TRUE';
      continue;
    }
    final value = unescape(line.substring(separator + 1));
    if (value.isEmpty || value.length > 300 || _control.hasMatch(value)) {
      continue;
    }
    switch (key) {
      case 'FN':
        name ??= value;
      case 'TEL':
        fields.putIfAbsent(
          ContactField.phone,
          () => _stripScheme(value, 'tel'),
        );
      case 'EMAIL':
        fields.putIfAbsent(
          ContactField.email,
          () => _stripScheme(value, 'mailto'),
        );
      case 'NOTE':
        if (value.startsWith('Discord ') && value.length > 8) {
          fields.putIfAbsent(ContactField.discord, () => value.substring(8));
        }
      case 'URL':
      case 'X-SOCIALPROFILE':
        final link = _https(value);
        if (link == null) continue;
        final platform = ContactField.values
            .skip(2)
            .where((field) => _socialLink(field, link) != null)
            .firstOrNull;
        if (platform != null) {
          fields.putIfAbsent(platform, () => value);
        } else if (key == 'URL' && _website(link) != null) {
          fields.putIfAbsent(ContactField.website, () => value);
        }
      default:
        if (_platformProperties[key] case final field?) {
          fields.putIfAbsent(field, () => value);
        }
    }
  }
  return name == null
      ? null
      : SavedContact(
          name,
          fields,
          allowResharing: permissionCount == 1 && permissionGranted,
        );
}

String _stripScheme(String value, String scheme) =>
    value.toLowerCase().startsWith('$scheme:')
    ? value.substring(scheme.length + 1)
    : value;

String? _phoneNumber(String value) {
  if (!_phoneCharacters.hasMatch(value)) return null;
  final number = value.replaceAll(RegExp(r'[() .-]'), '');
  return _phoneDigits.hasMatch(number) ? number : null;
}

Uri? _https(String value) {
  if (value.contains(r'\') || RegExp(r'\s').hasMatch(value)) return null;
  final uri = Uri.tryParse(value);
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          !uri.authority.contains('@') &&
          (!uri.hasPort || uri.port == 443)
      ? uri
      : null;
}

Uri? _website(Uri url) {
  final host = url.host;
  // Offline validation can only check the address syntax, not DNS.
  if (!_publicDomain.hasMatch(host) ||
      host.length > 253 ||
      _localDomains.contains(host.split('.').last) ||
      url.authority.contains('%')) {
    return null;
  }
  return url;
}

bool _isTelegramHandle(String value) =>
    _telegramHandle.hasMatch(value) &&
    !_telegramRoutes.contains(value.toLowerCase());

bool _handle(String value, {String pattern = r'[A-Za-z0-9_.-]'}) =>
    RegExp('^$pattern{1,100}\$').hasMatch(value);

Uri _profile(String host, List<String> segments) =>
    Uri(scheme: 'https', host: host, pathSegments: segments);

Uri? _socialLink(ContactField field, Uri uri) {
  final host = uri.host;
  final parts = uri.pathSegments.where((part) => part.isNotEmpty).toList();
  bool isHost(String domain) => host == domain || host == 'www.$domain';
  bool route(String prefix, [bool Function(String)? allow]) =>
      parts.length == 2 &&
      parts.first == prefix &&
      (allow ?? _handle)(parts.last);

  // Reconstruct approved URLs. Except for address tokens needed by a service,
  // query strings and fragments are not part of a contact action.
  return switch (field) {
    ContactField.discord
        when isHost('discord.com') && route('users', _discordUser.hasMatch) =>
      _profile('discord.com', parts),
    ContactField.signal
        when host == 'signal.me' &&
            parts.isEmpty &&
            RegExp(r'^p\/(?:\+)?[1-9][0-9]{6,14}$|^eu\/[A-Za-z0-9_-]+$')
                .hasMatch(uri.fragment) =>
      Uri(
        scheme: 'https',
        host: 'signal.me',
        path: '/',
        fragment: uri.fragment,
      ),
    ContactField.instagram
        when isHost('instagram.com') &&
            parts.length == 1 &&
            _handle(parts.first, pattern: r'[A-Za-z0-9_.]') =>
      _profile('www.instagram.com', parts),
    ContactField.threads
        when (isHost('threads.com') || isHost('threads.net')) &&
            parts.length == 1 &&
            parts.first.startsWith('@') &&
            _handle(parts.first.substring(1), pattern: r'[A-Za-z0-9_.]') =>
      _profile('www.threads.com', parts),
    ContactField.telegram
        when (host == 't.me' || isHost('telegram.me')) &&
            parts.length == 1 &&
            _isTelegramHandle(parts.first) =>
      _profile('t.me', parts),
    ContactField.whatsapp
        when host == 'wa.me' &&
            parts.length == 1 &&
            _international.hasMatch('+${parts.first}') =>
      _profile('wa.me', parts),
    ContactField.whatsapp
        when host == 'wa.me' && route('message', _opaqueToken.hasMatch) =>
      _profile('wa.me', parts),
    ContactField.messenger
        when host == 'm.me' && parts.length == 1 && _handle(parts.first) =>
      _profile('m.me', parts),
    ContactField.messenger
        when isHost('facebook.com') &&
            parts.length == 1 &&
            parts.first == 'profile.php' &&
            RegExp(r'^[0-9]+$').hasMatch(uri.queryParameters['id'] ?? '') =>
      Uri.https('www.facebook.com', '/profile.php', {
        'id': uri.queryParameters['id']!,
      }),
    ContactField.messenger
        when isHost('facebook.com') &&
            parts.length == 1 &&
            _handle(parts.first, pattern: r'[A-Za-z0-9_.]') &&
            !parts.first.endsWith('.php') =>
      _profile('www.facebook.com', parts),
    ContactField.snapchat when isHost('snapchat.com') && route('add') =>
      _profile('www.snapchat.com', parts),
    ContactField.slack
        when (host == 'app.slack.com' ||
                RegExp(r'^[a-z0-9-]+\.slack\.com$').hasMatch(host)) &&
            (parts.length == 3 &&
                    parts.first == 'team' &&
                    RegExp(r'^[TE][A-Z0-9]+$').hasMatch(parts[1]) &&
                    RegExp(r'^[UW][A-Z0-9]+$').hasMatch(parts[2]) ||
                parts.length == 2 &&
                    parts.first == 'team' &&
                    RegExp(r'^[UW][A-Z0-9]+$').hasMatch(parts[1])) =>
      _profile(host, parts),
    ContactField.slack
        when RegExp(r'^[a-z0-9-]+\.enterprise\.slack\.com$').hasMatch(host) &&
            route('user', RegExp(r'^@[UW][A-Z0-9]+$').hasMatch) =>
      _profile(host, parts),
    ContactField.linkedin
        when _linkedinHost.hasMatch(host) &&
            route('in', _linkedinSlug.hasMatch) =>
      _profile('www.linkedin.com', parts),
    ContactField.reddit
        when isHost('reddit.com') && (route('user') || route('u')) =>
      _profile('www.reddit.com', ['user', parts.last]),
    ContactField.twitch
        when isHost('twitch.tv') &&
            parts.length == 1 &&
            _handle(parts.first, pattern: r'[A-Za-z0-9_]') =>
      _profile('www.twitch.tv', parts),
    ContactField.youtube
        when isHost('youtube.com') &&
            (parts.length == 1 &&
                    parts.first.startsWith('@') &&
                    parts.first.length > 1 &&
                    !RegExp(r'[/?#\\\x00-\x20\x7f]').hasMatch(parts.first) ||
                route('channel', _opaqueToken.hasMatch) ||
                route('c', _opaqueToken.hasMatch) ||
                route('user', _opaqueToken.hasMatch)) =>
      _profile('www.youtube.com', parts),
    _ => null,
  };
}

/// Returns a safe, user-initiated action for a shared field, or null when the
/// recipient must copy the value instead. This does not resolve identities,
/// make a network request, open anything, or send a friend/message request.
Uri? contactActionUri(ContactField field, String value) {
  final clean = value.trim();
  if (clean.isEmpty || clean.length > 300 || _control.hasMatch(clean)) {
    return null;
  }
  if (field == ContactField.email) {
    final address = _stripScheme(clean, 'mailto');
    return _email.hasMatch(address)
        ? Uri(scheme: 'mailto', path: address)
        : null;
  }
  if (field == ContactField.phone) {
    final number = _phoneNumber(_stripScheme(clean, 'tel'));
    return number == null ? null : Uri(scheme: 'tel', path: number);
  }
  final address = switch (field) {
    ContactField.linkedin
        when RegExp(
          r'^(?:(?:www|[a-z]{2})\.)?linkedin\.com/in/',
          caseSensitive: false,
        ).hasMatch(clean) =>
      'https://$clean',
    ContactField.discord
        when RegExp(
          r'^(?:www\.)?discord\.com/users/',
          caseSensitive: false,
        ).hasMatch(clean) =>
      'https://$clean',
    _ => clean,
  };
  if (_https(address) case final uri?) {
    return (field == ContactField.website || field == ContactField.other)
        ? _website(uri)
        : _socialLink(field, uri);
  }
  final number = field == ContactField.whatsapp ? _phoneNumber(clean) : null;
  final handle = clean.replaceFirst(RegExp(r'^@'), '');
  return switch (field) {
    // A numeric ID or an explicit Discord profile link identifies a route.
    // Usernames are not IDs: keep those copy-only, without attempting lookup.
    ContactField.discord when _discordUser.hasMatch(clean) => _profile(
      'discord.com',
      ['users', clean],
    ),
    ContactField.linkedin when _linkedinSlug.hasMatch(handle) => _profile(
      'www.linkedin.com',
      ['in', handle],
    ),
    ContactField.instagram when _handle(handle, pattern: r'[A-Za-z0-9_.]') =>
      _profile('www.instagram.com', [handle]),
    ContactField.threads when _handle(handle, pattern: r'[A-Za-z0-9_.]') =>
      _profile('www.threads.com', ['@$handle']),
    ContactField.telegram when _isTelegramHandle(handle) => _profile('t.me', [
      handle,
    ]),
    ContactField.whatsapp
        when number != null && _international.hasMatch(number) =>
      _profile('wa.me', [number.substring(1)]),
    ContactField.snapchat when _handle(handle) => _profile('www.snapchat.com', [
      'add',
      handle,
    ]),
    ContactField.reddit
        when _handle(handle.replaceFirst(RegExp(r'^/?u/'), '')) =>
      _profile('www.reddit.com', [
        'user',
        handle.replaceFirst(RegExp(r'^/?u/'), ''),
      ]),
    ContactField.twitch when _handle(handle, pattern: r'[A-Za-z0-9_]') =>
      _profile('www.twitch.tv', [handle]),
    ContactField.youtube
        when handle.isNotEmpty &&
            !RegExp(r'[/?#:;@%\\\s\x00-\x1f\x7f]').hasMatch(handle) =>
      _profile('www.youtube.com', ['@$handle']),
    _ => null,
  };
}
