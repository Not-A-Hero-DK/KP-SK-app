import 'contact_card.dart';

/// The editor's last state, separate from both scanned contacts and QR data.
class ContactDraft {
  ContactDraft({
    this.name = '',
    Map<ContactField, String> fields = const {},
    Set<ContactField> selected = const {},
    this.allowResharing = false,
  }) : fields = Map.unmodifiable(fields),
       selected = Set.unmodifiable(selected.where(fields.containsKey));

  factory ContactDraft.fromJson(Map<String, dynamic> json) {
    final rawFields = json['fields'];
    final rawSelected = json['selected'];
    return ContactDraft(
      name: json['name'] is String ? json['name'] as String : '',
      fields: {
        if (rawFields is Map)
          for (final field in ContactField.values)
            if (rawFields[field.name] case final String value
                when value.isNotEmpty)
              field: value,
      },
      selected: {
        if (rawSelected is List)
          for (final field in ContactField.values)
            if (rawSelected.contains(field.name)) field,
      },
      allowResharing: json['allowResharing'] == true,
    );
  }

  final String name;
  final Map<ContactField, String> fields;
  final Set<ContactField> selected;
  final bool allowResharing;

  Map<ContactField, String> get visibleFields => {
    for (final field in ContactField.values)
      if (selected.contains(field) && (fields[field]?.isNotEmpty ?? false))
        field: fields[field]!,
  };

  String? get vCard => name.trim().isEmpty
      ? null
      : buildContactVCard(name, visibleFields, allowResharing: allowResharing);

  Map<String, dynamic> toJson() => {
    'name': name,
    'fields': {for (final entry in fields.entries) entry.key.name: entry.value},
    'selected': [for (final field in selected) field.name],
    'allowResharing': allowResharing,
  };
}

abstract interface class ContactDraftStore {
  Future<ContactDraft> read();
  Future<void> write(ContactDraft value);
}

/// Keeps re-opening the editor responsive while sequencing writes on disk.
class ContactDraftRepository {
  ContactDraftRepository(this._store);
  final ContactDraftStore _store;
  ContactDraft? _current;
  Future<ContactDraft>? _reading;
  Future<void> _writing = Future.value();

  Future<ContactDraft> read() async => _current ?? await (_reading ??= _read());

  Future<ContactDraft> _read() async {
    try {
      final restored = await _store.read();
      return _current ??= restored;
    } catch (_) {
      // Unavailable storage should not prevent editing a new card.
      return _current ??= ContactDraft();
    }
  }

  Future<void> save(ContactDraft value) {
    _current = value;
    final write = _writing.then((_) async {
      if (identical(_current, value)) await _store.write(value);
    });
    _writing = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return write;
  }
}
