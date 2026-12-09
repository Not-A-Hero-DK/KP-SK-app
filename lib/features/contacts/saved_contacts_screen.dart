import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/generated/app_localizations.dart';
import 'contact_card.dart';
import 'contact_draft.dart';
import 'contact_qr_scanner.dart';
import 'contact_share_screen.dart';

export 'contact_card.dart'
    show SavedContact, SavedContactsStore, parseContactVCard;

void openSavedContacts(
  BuildContext context,
  SavedContactsStore store, {
  ContactDraftRepository? drafts,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SavedContactsScreen(store: store, drafts: drafts),
    ),
  );
}

class SavedContactsScreen extends StatefulWidget {
  const SavedContactsScreen({
    super.key,
    required this.store,
    this.scan,
    this.openLink,
    this.drafts,
  });

  final SavedContactsStore store;
  final ContactDraftRepository? drafts;
  final Future<String?> Function(BuildContext)? scan;
  final Future<bool> Function(Uri)? openLink;

  @override
  State<SavedContactsScreen> createState() => _SavedContactsScreenState();
}

class _SavedContactsScreenState extends State<SavedContactsScreen> {
  final _query = TextEditingController();
  List<SavedContact> _contacts = const [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _busy = false;
  bool _openingMyQr = false;

  Future<void> _showMyQr() async {
    if (_openingMyQr) return;
    _openingMyQr = true;
    try {
      await openMyContactQr(context, drafts: widget.drafts);
    } finally {
      _openingMyQr = false;
    }
  }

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

  void _notice(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<bool> _write(List<SavedContact> contacts) async {
    try {
      await widget.store.write(contacts);
      if (mounted) setState(() => _contacts = contacts);
      return true;
    } catch (_) {
      if (mounted) {
        _notice(AppLocalizations.of(context)!.savedContactsWriteFailed);
      }
      return false;
    }
  }

  Future<void> _scan() async {
    if (_busy || _loading || _loadFailed) return;
    final s = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      final card =
          await (widget.scan?.call(context) ??
              scanContactQrCode(
                context,
                title: s.contactScanQr,
                instruction: s.contactScanInstruction,
                permissionDenied: s.contactCameraDenied,
                unavailable: s.contactCameraUnavailable,
              ));
      if (!mounted || card == null) return;
      final contact = parseContactVCard(card);
      if (contact == null) {
        _notice(s.contactInvalidQr);
        return;
      }
      final duplicate = _contacts.indexWhere(contact.sameOriginalContact);
      if (duplicate >= 0) {
        final existing = _contacts[duplicate];
        if (existing.allowResharing == contact.allowResharing) {
          await _show(existing, scanSuccessful: true);
        } else {
          final updated = existing.copyWith(
            allowResharing: contact.allowResharing,
          );
          final next = [..._contacts]..[duplicate] = updated;
          if (await _write(next) && mounted) {
            await _show(updated, scanSuccessful: true);
          }
        }
        return;
      }
      if (!await _write([..._contacts, contact]) || !mounted) return;
      if (_query.text.isNotEmpty) setState(_query.clear);
      await _show(contact, scanSuccessful: true);
    } catch (_) {
      if (mounted) _notice(s.contactCameraUnavailable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _show(
    SavedContact contact, {
    bool scanSuccessful = false,
  }) async {
    var current = contact;
    Future<bool> saveContact(SavedContact updated) async {
      final saved = await _write([
        for (final entry in _contacts)
          identical(entry, current) ? updated : entry,
      ]);
      if (saved) current = updated;
      return saved;
    }

    final remove = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _ContactDetails(
          contact: contact,
          openLink: widget.openLink,
          saveContact: saveContact,
          scanSuccessful: scanSuccessful,
        ),
      ),
    );
    if (remove != true || !mounted) return;
    await _write(
      _contacts.where((entry) => !identical(entry, current)).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final query = _query.text.trim().toLowerCase();
    final matches =
        _contacts
            .where(
              (contact) => [
                contact.name,
                ...contact.fields.values,
                contact.note,
              ].any((value) => value.toLowerCase().contains(query)),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    return Scaffold(
      appBar: AppBar(
        title: Text(s.savedContacts),
        actions: [
          if (MediaQuery.sizeOf(context).width >= 360 &&
              MediaQuery.textScalerOf(context).scale(14) <= 17)
            TextButton.icon(
              key: const Key('contacts-show-my-qr'),
              onPressed: _showMyQr,
              icon: const Icon(Icons.qr_code_2),
              label: Text(s.contactShowMyQr),
            )
          else
            IconButton(
              key: const Key('contacts-show-my-qr'),
              tooltip: s.contactShowMyQr,
              onPressed: _showMyQr,
              icon: const Icon(Icons.qr_code_2),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FilledButton.icon(
                  onPressed: _busy || _loading || _loadFailed ? null : _scan,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: Text(s.contactScanQr),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
                const SizedBox(height: 12),
                Text(s.savedContactsIntro, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 16),
                if (_loading) const LinearProgressIndicator(),
                if (_loadFailed) ...[
                  Text(s.savedContactsReadFailed),
                  TextButton(onPressed: _load, child: Text(s.retry)),
                ],
                if (!_loading && !_loadFailed) ...[
                  if (_contacts.isNotEmpty) ...[
                    TextField(
                      controller: _query,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: s.searchSavedContacts,
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (matches.isEmpty)
                    Card.outlined(
                      child: ListTile(
                        leading: const Icon(Icons.contacts_outlined),
                        title: Text(
                          _contacts.isEmpty
                              ? s.savedContactsEmpty
                              : s.savedContactsNoMatches,
                        ),
                      ),
                    ),
                  if (matches.isNotEmpty)
                    Card.outlined(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final (index, contact) in matches.indexed) ...[
                            if (index != 0) const Divider(height: 1),
                            ListTile(
                              leading: const CircleAvatar(
                                child: Icon(Icons.person_outline),
                              ),
                              title: Text(contact.name),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: _busy ? null : () => _show(contact),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ContactDetails extends StatefulWidget {
  const _ContactDetails({
    required this.contact,
    required this.openLink,
    required this.saveContact,
    required this.scanSuccessful,
  });

  final SavedContact contact;
  final Future<bool> Function(Uri)? openLink;
  final Future<bool> Function(SavedContact) saveContact;
  final bool scanSuccessful;

  @override
  State<_ContactDetails> createState() => _ContactDetailsState();
}

class _ContactDetailsState extends State<_ContactDetails> {
  late SavedContact _contact = widget.contact;
  bool _saving = false;

  Future<bool> _save(SavedContact updated) async {
    if (_saving) return false;
    setState(() => _saving = true);
    final saved = await widget.saveContact(updated);
    if (!mounted) return saved;
    setState(() {
      if (saved) _contact = updated;
      _saving = false;
    });
    return saved;
  }

  Future<String?> _editValue({
    required String label,
    required String initialValue,
    required String id,
    ContactField? field,
  }) async {
    final s = AppLocalizations.of(context)!;
    final m = MaterialLocalizations.of(context);
    var draft = initialValue;
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          void submit() {
            if (field != null || draft.trim().isNotEmpty) {
              Navigator.of(context).pop(draft.trim());
            }
          }

          return AlertDialog(
            scrollable: true,
            title: Text(label),
            content: TextFormField(
              key: ValueKey(id),
              autofocus: true,
              initialValue: initialValue,
              maxLength: field == null ? 80 : 300,
              keyboardType: switch (field) {
                ContactField.email => TextInputType.emailAddress,
                ContactField.phone => TextInputType.phone,
                ContactField.website ||
                ContactField.linkedin => TextInputType.url,
                _ => TextInputType.text,
              },
              onChanged: (value) => update(() => draft = value),
              onFieldSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: field == null ? s.contactDisplayName : label,
                helperText: s.contactLocalEditNotice,
                helperMaxLines: 5,
                border: const OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(m.cancelButtonLabel),
              ),
              FilledButton(
                onPressed: field != null || draft.trim().isNotEmpty
                    ? submit
                    : null,
                child: Text(m.saveButtonLabel),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editName() async {
    final result = await _editValue(
      label: AppLocalizations.of(context)!.contactEditName,
      initialValue: _contact.name,
      id: 'edit-saved-contact-name',
    );
    if (!mounted || result == null || result == _contact.name) return;
    await _save(_contact.copyWith(name: result));
  }

  Future<void> _editField(ContactField field) async {
    final initialValue = _contact.fields[field] ?? '';
    final result = await _editValue(
      label: contactFieldLabel(field, AppLocalizations.of(context)!),
      initialValue: initialValue,
      id: 'edit-saved-field-${field.name}',
      field: field,
    );
    if (!mounted || result == null || result == initialValue) return;
    final fields = {..._contact.fields};
    if (result.isEmpty) {
      fields.remove(field);
    } else {
      fields[field] = result;
    }
    await _save(_contact.copyWith(fields: fields));
  }

  Future<void> _addField() async {
    final s = AppLocalizations.of(context)!;
    final fields = ContactField.values.where(
      (f) => !_contact.fields.containsKey(f),
    );
    final field = await showDialog<ContactField>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(s.contactAddDetail),
        children: [
          for (final field in fields)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(field),
              child: Text(contactFieldLabel(field, s)),
            ),
        ],
      ),
    );
    if (mounted && field != null) await _editField(field);
  }

  Future<void> _open(BuildContext context, Uri uri) async {
    var opened = false;
    try {
      opened =
          await (widget.openLink?.call(uri) ??
              launchUrl(uri, mode: LaunchMode.externalApplication));
    } catch (_) {
      // The visible copy action remains available if there is no handler.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.guideOpenLinkFailed),
        ),
      );
    }
  }

  Future<void> _remove(BuildContext context) async {
    final s = AppLocalizations.of(context)!;
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.removeSavedContact),
        content: Text(_contact.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.removeSavedContact),
          ),
        ],
      ),
    );
    if (remove == true && context.mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.contactDetailsTitle),
        actions: [
          IconButton(
            tooltip: s.removeSavedContact,
            onPressed: _saving ? null : () => _remove(context),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.scanSuccessful) ...[
                  Semantics(
                    liveRegion: true,
                    child: Card.outlined(
                      color: theme.colorScheme.primaryContainer,
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: const Icon(Icons.check_circle_outline),
                        title: Text(s.contactScanSuccess),
                        subtitle: Text(
                          s.contactScanSavedName(widget.contact.name),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          _contact.name,
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('edit-contact-name'),
                      tooltip: s.contactEditName,
                      onPressed: _saving ? null : _editName,
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _PrivateNoteCard(
                  initialNote: _contact.note,
                  onSave: (note) => _save(_contact.withNote(note)),
                ),
                const SizedBox(height: 16),
                if (_contact.allowResharing) ...[
                  Card.outlined(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.contactResharePermitted,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          OutlinedButton.icon(
                            onPressed: () =>
                                openForwardedContact(context, _contact),
                            icon: const Icon(Icons.qr_code_2),
                            label: Text(s.contactShareSaved),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_contact.fields.isEmpty && _contact.originalFields.isEmpty)
                  Text(s.contactNoSharedFields),
                if (_contact.fields.isNotEmpty)
                  Card.outlined(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final field in ContactField.values)
                          if (_contact.fields[field] case final value?)
                            _field(context, field, value),
                      ],
                    ),
                  ),
                if (_contact.fields.length < ContactField.values.length) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    key: const Key('add-saved-contact-detail'),
                    onPressed: _saving ? null : _addField,
                    icon: const Icon(Icons.add),
                    label: Text(s.contactAddDetail),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(BuildContext context, ContactField field, String value) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final uri = contactActionUri(field, value);
    final hint = field == ContactField.discord && uri == null
        ? s.contactDiscordAddHint
        : null;
    final style = theme.textTheme.bodyMedium;
    final display = Text(
      value,
      style: uri == null
          ? style
          : style?.copyWith(
              color: theme.colorScheme.primary,
              decoration: TextDecoration.underline,
            ),
    );
    return ListTile(
      leading: ContactFieldMark(field),
      title: Text(contactFieldLabel(field, s)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (uri == null) display else Semantics(link: true, child: display),
          if (hint != null) ...[const SizedBox(height: 4), Text(hint)],
        ],
      ),
      onTap: uri == null ? null : () => _open(context, uri),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: MaterialLocalizations.of(context).copyButtonLabel,
            onPressed: () => copyContactValue(
              context,
              field == ContactField.discord && uri == null
                  ? value.replaceFirst(
                      RegExp(r'^@(?=[A-Za-z0-9._]{2,32}$)'),
                      '',
                    )
                  : value,
            ),
            icon: const Icon(Icons.copy_outlined),
          ),
          IconButton(
            key: ValueKey('edit-saved-contact-${field.name}'),
            tooltip: s.contactEditDetail,
            onPressed: _saving ? null : () => _editField(field),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
    );
  }
}

class _PrivateNoteCard extends StatefulWidget {
  const _PrivateNoteCard({required this.initialNote, required this.onSave});

  final String initialNote;
  final Future<bool> Function(String) onSave;

  @override
  State<_PrivateNoteCard> createState() => _PrivateNoteCardState();
}

class _PrivateNoteCardState extends State<_PrivateNoteCard> {
  late String _note = widget.initialNote;
  final _draft = TextEditingController();
  bool _editing = false;
  bool _saving = false;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _edit() {
    _draft.text = _note;
    _draft.selection = TextSelection.collapsed(offset: _draft.text.length);
    setState(() => _editing = true);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final note = _draft.text.trim();
    final saved = await widget.onSave(note);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (saved) {
        _note = note;
        _editing = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.sticky_note_2_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      s.contactPrivateNote,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(s.contactNotePrivacy, style: theme.textTheme.bodySmall),
            if (_editing) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('private-contact-note-field'),
                controller: _draft,
                autofocus: true,
                enabled: !_saving,
                minLines: 3,
                maxLines: 6,
                maxLength: 1000,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(
                  labelText: s.contactPrivateNote,
                  hintText: s.contactNotePrompt,
                  alignLabelWithHint: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() => _editing = false),
                    child: Text(
                      MaterialLocalizations.of(context).cancelButtonLabel,
                    ),
                  ),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(s.contactSaveNote),
                  ),
                ],
              ),
            ] else ...[
              if (_note.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(_note),
              ],
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _edit,
                  icon: Icon(_note.isEmpty ? Icons.add : Icons.edit_outlined),
                  label: Text(
                    _note.isEmpty ? s.contactAddNote : s.contactEditNote,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
