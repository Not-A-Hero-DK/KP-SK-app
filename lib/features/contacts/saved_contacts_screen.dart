import 'package:material_ui/material_ui.dart';

import '../../app/edition.dart';

import '../../l10n/generated/app_localizations.dart';
import 'contact_share_screen.dart';

class SavedContact {
  SavedContact(String name, Map<ContactField, String> fields)
    : name = name.trim(),
      fields = Map.unmodifiable(fields);

  factory SavedContact.fromJson(Map<String, dynamic> data) {
    final rawFields = data['fields'] as Map<String, dynamic>;
    return SavedContact(data['name'] as String, {
      for (final field in ContactField.values)
        if (rawFields[field.name] case final String value) field: value,
    });
  }

  final String name;
  final Map<ContactField, String> fields;

  Map<String, dynamic> toJson() => {
    'name': name,
    'fields': {for (final entry in fields.entries) entry.key.name: entry.value},
  };
}

abstract interface class SavedContactsStore {
  Future<List<SavedContact>> read();
  Future<void> write(List<SavedContact> contacts);
}

SavedContact? parseContactVCard(String text) {
  if (text.length > 8192) return null;
  final lines = text
      .trim()
      .replaceAll(RegExp(r'\r\n|\r'), '\n')
      .replaceAll(RegExp(r'\n[ \t]'), '')
      .split('\n');
  if (lines.first.trim().toUpperCase() != 'BEGIN:VCARD' ||
      lines.last.trim().toUpperCase() != 'END:VCARD' ||
      lines
              .where((line) => line.trim().toUpperCase() == 'BEGIN:VCARD')
              .length !=
          1) {
    return null;
  }
  String unescape(String value) => value
      .replaceAllMapped(
        RegExp(r'\\([nN\\,;])'),
        (match) => match[1]!.toLowerCase() == 'n' ? ' ' : match[1]!,
      )
      .trim();
  String? name;
  final fields = <ContactField, String>{};
  for (final line in lines.skip(1).take(lines.length - 2)) {
    final separator = line.indexOf(':');
    if (separator <= 0) continue;
    final key = line.substring(0, separator).split(';').first.toUpperCase();
    final value = unescape(line.substring(separator + 1));
    if (value.isEmpty || value.length > 200) continue;
    switch (key) {
      case 'FN':
        name ??= value;
      case 'TEL':
        fields.putIfAbsent(
          ContactField.phone,
          () => value.startsWith('tel:') ? value.substring(4) : value,
        );
      case 'EMAIL':
        fields.putIfAbsent(ContactField.email, () => value);
      case 'NOTE':
        if (value.startsWith('Discord ') && value.length > 8) {
          fields.putIfAbsent(ContactField.discord, () => value.substring(8));
        }
    }
  }
  return name == null ? null : SavedContact(name, fields);
}

void openSavedContacts(BuildContext context, SavedContactsStore store) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => SavedContactsScreen(store: store)),
  );
}

class SavedContactsScreen extends StatefulWidget {
  const SavedContactsScreen({super.key, required this.store});

  final SavedContactsStore store;

  @override
  State<SavedContactsScreen> createState() => _SavedContactsScreenState();
}

class _SavedContactsScreenState extends State<SavedContactsScreen> {
  final _query = TextEditingController();
  List<SavedContact> _contacts = const [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _saving = false;
  ContactField? _platform;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final result = await widget.store.read();
      if (mounted) setState(() => _contacts = result);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(List<SavedContact> contacts) async {
    if (_saving || _loading || _loadFailed) return;
    setState(() => _saving = true);
    try {
      await widget.store.write(contacts);
      if (mounted) setState(() => _contacts = contacts);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.savedContactsWriteFailed,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _import() async {
    final contact = await showModalBottomSheet<SavedContact>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _ImportCard(),
    );
    if (!mounted || contact == null) return;
    await _save([..._contacts, contact]);
  }

  Future<void> _remove(SavedContact contact) async {
    final strings = AppLocalizations.of(context)!;
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.removeSavedContact),
        content: Text(contact.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.removeSavedContact),
          ),
        ],
      ),
    );
    if (!mounted || remove != true) return;
    await _save(
      _contacts.where((entry) => !identical(entry, contact)).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final query = _query.text.trim().toLowerCase();
    final platforms = ContactField.values
        .where(
          (field) =>
              _contacts.any((contact) => contact.fields.containsKey(field)),
        )
        .toList();
    final selected = platforms.contains(_platform) ? _platform : null;
    final matches =
        _contacts
            .where(
              (contact) =>
                  selected == null || contact.fields.containsKey(selected),
            )
            .where(
              (contact) => [
                contact.name,
                ...contact.fields.values,
              ].any((value) => value.toLowerCase().contains(query)),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surfaceContainerLow,
        centerTitle: true,
        titleTextStyle: theme.textTheme.titleMedium,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(strings.savedContacts, softWrap: true)),
            const SizedBox(width: 8),
            if (!_loading && !_loadFailed)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    '${_contacts.length}',
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            color: scheme.primary,
            tooltip: strings.shareMyContact,
            onPressed: () => openContactSharing(context),
            icon: const Icon(Icons.qr_code_2),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (!_loading && !_loadFailed)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  border: Border(
                    bottom: BorderSide(color: scheme.outlineVariant),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _query,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: strings.searchSavedContacts,
                          prefixIcon: const Icon(Icons.search),
                          border: const OutlineInputBorder(),
                          filled: true,
                          fillColor: scheme.surface,
                        ),
                      ),
                      if (platforms.isNotEmpty)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: Text(
                                  '${strings.contactAllPlatforms} (${_contacts.length})',
                                ),
                                selected: selected == null,
                                onSelected: (_) =>
                                    setState(() => _platform = null),
                              ),
                              for (final field in platforms) ...[
                                const SizedBox(width: 8),
                                ChoiceChip(
                                  label: Text(
                                    contactFieldLabel(field, strings),
                                  ),
                                  selected: selected == field,
                                  onSelected: (checked) => setState(
                                    () => _platform = checked ? field : null,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    strings.savedContactsIntro,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_loading) const LinearProgressIndicator(),
                  if (_loadFailed) ...[
                    Text(strings.savedContactsReadFailed),
                    TextButton(onPressed: _load, child: Text(strings.retry)),
                  ],
                  if (!_loading && !_loadFailed) ...[
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : _import,
                        icon: const Icon(Icons.add),
                        label: Text(strings.importContact),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (matches.isEmpty)
                      Text(
                        _contacts.isEmpty
                            ? strings.savedContactsEmpty
                            : strings.savedContactsNoMatches,
                      ),
                    for (final contact in matches) ...[
                      _SavedContactCard(
                        contact: contact,
                        remove: _saving ? null : () => _remove(contact),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedContactCard extends StatelessWidget {
  const _SavedContactCard({required this.contact, this.remove});

  final SavedContact contact;
  final VoidCallback? remove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppLocalizations.of(context)!;
    return Card(
      margin: EdgeInsets.zero,
      color: theme.brightness == Brightness.dark
          ? scheme.surfaceContainerLow
          : scheme.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      contact.name,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: strings.removeSavedContact,
                  onPressed: remove,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            if (contact.fields.isNotEmpty) const Divider(height: 1),
            for (final field in contact.fields.entries)
              Row(
                children: [
                  Icon(
                    contactFieldIcon(field.key),
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${contactFieldLabel(field.key, strings)}: ${field.value}',
                      style: StitchType.mono(theme.textTheme.bodyMedium),
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).copyButtonLabel,
                    onPressed: () => copyContactValue(context, field.value),
                    icon: const Icon(Icons.copy_outlined),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ImportCard extends StatefulWidget {
  const _ImportCard();

  @override
  State<_ImportCard> createState() => _ImportCardState();
}

class _ImportCardState extends State<_ImportCard> {
  final _data = TextEditingController();

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final contact = parseContactVCard(_data.text);
    return SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        children: [
          Text(
            strings.importContact,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _data,
            maxLines: 5,
            maxLength: 8192,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: strings.pasteContactCard,
              errorText: _data.text.isNotEmpty && contact == null
                  ? strings.unrecognisedContactCard
                  : null,
            ),
          ),
          if (contact != null) ...[
            ListTile(
              title: Text(contact.name),
              subtitle: contact.fields.isEmpty
                  ? null
                  : Text(
                      [
                        for (final field in contact.fields.entries)
                          '${contactFieldLabel(field.key, strings)}: ${field.value}',
                      ].join('\n'),
                    ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, contact),
              child: Text(strings.saveImportedContact),
            ),
          ],
        ],
      ),
    );
  }
}
