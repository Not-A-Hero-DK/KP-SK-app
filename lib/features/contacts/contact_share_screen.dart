import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';

import 'contact_card.dart';
import 'contact_draft.dart';

export 'contact_card.dart' show ContactField, buildContactVCard;

Future<void> copyContactValue(BuildContext context, String value) async {
  final strings = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  var copied = false;
  try {
    await Clipboard.setData(ClipboardData(text: value));
    copied = true;
  } catch (_) {
    // Surface clipboard permission/platform errors rather than claiming success.
  }
  if (context.mounted) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          copied ? strings.contactCopied : strings.contactCopyFailed,
        ),
      ),
    );
  }
}

Future<void> openContactSharing(
  BuildContext context, {
  ContactDraftRepository? drafts,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => ContactShareScreen(drafts: drafts)),
);

Future<void> openMyContactQr(
  BuildContext context, {
  ContactDraftRepository? drafts,
}) async {
  final draft = await drafts?.read();
  if (!context.mounted) return;
  final card = draft?.vCard;
  if (draft == null || card == null || !fitsContactQrBudget(card)) {
    await openContactSharing(context, drafts: drafts);
    return;
  }
  await _showPersonalQr(context, draft);
}

Future<void> _showPersonalQr(BuildContext context, ContactDraft draft) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ContactPreview(
          name: draft.name.trim(),
          fields: draft.visibleFields,
          allowResharing: draft.allowResharing,
        ),
      ),
    );

void openForwardedContact(BuildContext context, SavedContact contact) {
  if (!contact.allowResharing) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _ContactPreview(
        name: contact.originalName,
        fields: contact.originalFields,
        forwarding: true,
      ),
    ),
  );
}

class ContactShareScreen extends StatefulWidget {
  const ContactShareScreen({super.key, this.drafts});

  final ContactDraftRepository? drafts;

  @override
  State<ContactShareScreen> createState() => _ContactShareScreenState();
}

String contactFieldLabel(ContactField field, AppLocalizations strings) =>
    switch (field) {
      ContactField.email => strings.email,
      ContactField.phone => strings.contactPhone,
      ContactField.discord => strings.contactDiscord,
      ContactField.threads => 'Threads',
      ContactField.telegram => 'Telegram',
      ContactField.website => strings.contactWebsite,
      ContactField.other => strings.contactOther,
      ContactField.signal => 'Signal',
      ContactField.instagram => 'Instagram',
      ContactField.whatsapp => 'WhatsApp',
      ContactField.messenger => 'Facebook / Messenger',
      ContactField.snapchat => 'Snapchat',
      ContactField.slack => 'Slack',
      ContactField.reddit => 'Reddit',
      ContactField.twitch => 'Twitch',
      ContactField.youtube => 'YouTube',
      ContactField.linkedin => 'LinkedIn',
    };

class ContactFieldMark extends StatelessWidget {
  const ContactFieldMark(this.field, {super.key, this.size = 22});

  final ContactField field;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final generic = switch (field) {
      ContactField.email => Icons.alternate_email,
      ContactField.phone => Icons.phone_outlined,
      ContactField.website => Icons.language,
      ContactField.linkedin => Icons.work_outline,
      ContactField.other => Icons.notes_outlined,
      _ => null,
    };
    return ExcludeSemantics(
      child: generic != null
          ? Icon(generic, size: size, color: color)
          : SvgPicture.asset(
              'assets/contact_brands/${field.name}.svg',
              width: size,
              height: size,
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
            ),
    );
  }
}

class _ContactShareScreenState extends State<ContactShareScreen> {
  final _name = TextEditingController();
  final _fields = <ContactField, String>{};
  final _selected = <ContactField>{};
  bool _allowResharing = false;
  bool _loading = false;
  bool _reportedWriteFailure = false;

  ContactDraft get _draft => ContactDraft(
    name: _name.text,
    fields: _fields,
    selected: _selected,
    allowResharing: _allowResharing,
  );

  @override
  void initState() {
    super.initState();
    if (widget.drafts case final drafts?) {
      _loading = true;
      _restore(drafts);
    }
  }

  Future<void> _restore(ContactDraftRepository drafts) async {
    final restored = await drafts.read();
    if (!mounted) return;
    setState(() {
      _name.text = restored.name;
      _fields.addAll(restored.fields);
      _selected.addAll(restored.selected);
      _allowResharing = restored.allowResharing;
      _loading = false;
    });
  }

  Future<void> _saveDraft() async {
    final drafts = widget.drafts;
    if (drafts == null) return;
    try {
      await drafts.save(_draft);
      _reportedWriteFailure = false;
    } catch (_) {
      if (!mounted || _reportedWriteFailure) return;
      _reportedWriteFailure = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.savedContactsWriteFailed),
        ),
      );
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  static const _coreFields = [ContactField.email, ContactField.phone];

  static const _messagingFields = [
    ContactField.discord,
    ContactField.whatsapp,
    ContactField.telegram,
    ContactField.signal,
    ContactField.messenger,
    ContactField.snapchat,
    ContactField.slack,
  ];
  static const _socialFields = [
    ContactField.instagram,
    ContactField.threads,
    ContactField.linkedin,
    ContactField.reddit,
    ContactField.twitch,
    ContactField.youtube,
  ];

  Widget _fieldGroup(
    BuildContext context, {
    required String id,
    required String title,
    required IconData icon,
    required List<ContactField> fields,
  }) => _ContactSurface(
    padding: EdgeInsets.zero,
    child: ExpansionTile(
      key: PageStorageKey('contact-share-group-$id'),
      title: Text(title),
      leading: Icon(icon),
      maintainState: true,
      childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      children: [
        for (final field in fields) ...[
          _fieldTile(context, field),
          const SizedBox(height: 8),
        ],
      ],
    ),
  );

  Future<void> _editField(
    ContactField field, {
    bool includeAfterSave = false,
  }) async {
    final s = AppLocalizations.of(context)!;
    final m = MaterialLocalizations.of(context);
    final label = contactFieldLabel(field, s);
    final original = _fields[field] ?? '';
    var draft = original;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(label),
        content: TextFormField(
          key: ValueKey('edit-share-field-${field.name}'),
          autofocus: true,
          initialValue: original,
          maxLength: field == ContactField.other ? 120 : 180,
          onChanged: (value) => draft = value,
          keyboardType: switch (field) {
            ContactField.email => TextInputType.emailAddress,
            ContactField.phone => TextInputType.phone,
            ContactField.website || ContactField.linkedin => TextInputType.url,
            _ => TextInputType.text,
          },
          decoration: InputDecoration(
            labelText: label,
            helperText: switch (field) {
              ContactField.signal => s.contactSignalLinkHint,
              ContactField.discord => s.contactDiscordShareHint,
              ContactField.linkedin => s.contactLinkedInHint,
              ContactField.other => s.contactOtherSharedHint,
              _ => null,
            },
            helperMaxLines: 5,
            hintText: switch (field) {
              ContactField.website => 'https://',
              ContactField.email ||
              ContactField.phone ||
              ContactField.other => null,
              _ => s.contactHandleOrLink,
            },
            border: const OutlineInputBorder(),
          ),
          onFieldSubmitted: (_) => Navigator.of(context).pop(draft.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(m.cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(draft.trim()),
            child: Text(m.saveButtonLabel),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (result.isEmpty) {
        _fields.remove(field);
        _selected.remove(field);
      } else {
        _fields[field] = result;
        if (includeAfterSave) _selected.add(field);
      }
    });
    _saveDraft();
  }

  Widget _fieldTile(BuildContext context, ContactField field) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final label = contactFieldLabel(field, s);
    final value = _fields[field];
    final enabled = _selected.contains(field);
    return _ContactSurface(
      padding: const EdgeInsets.only(left: 12, right: 4),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              key: ValueKey('edit-contact-value-${field.name}'),
              onTap: () => _editField(field),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    ContactFieldMark(field),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(label, style: theme.textTheme.labelLarge),
                            if (value != null)
                              Text(
                                value,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.edit_outlined, size: 15),
                  ],
                ),
              ),
            ),
          ),
          Semantics(
            label: label,
            child: Transform.scale(
              scale: .68,
              transformHitTests: false,
              child: Switch(
                key: ValueKey('share-field-${field.name}'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                value: enabled,
                onChanged: (checked) {
                  if (checked && value == null) {
                    _editField(field, includeAfterSave: true);
                    return;
                  }
                  setState(() {
                    if (checked) {
                      _selected.add(field);
                    } else {
                      _selected.remove(field);
                    }
                  });
                  _saveDraft();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final draft = _draft;
    final card = draft.vCard;
    final overBudget = card != null && !fitsContactQrBudget(card);
    final canShowQr = card != null && !overBudget;
    return Scaffold(
      appBar: _contactAppBar(context, strings.shareMyContact),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _ContactSurface(
                        emphasized: true,
                        padding: EdgeInsets.zero,
                        child: InkWell(
                          key: const Key('contact-share-qr-preview'),
                          onTap: canShowQr
                              ? () => _showPersonalQr(context, draft)
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                Text(
                                  card == null
                                      ? strings.contactQrLabel
                                      : draft.name.trim(),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (overBudget)
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      strings.contactQrOverBudget,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: scheme.onPrimaryContainer,
                                      ),
                                    ),
                                  )
                                else
                                  ContactQrDisplay(data: card, width: 168),
                                if (canShowQr) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    strings.contactQrTapToEnlarge,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ContactSurface(
                        padding: const EdgeInsets.all(12),
                        child: TextFormField(
                          controller: _name,
                          maxLength: 80,
                          onChanged: (_) {
                            setState(() {});
                            _saveDraft();
                          },
                          style: TextStyle(color: scheme.onPrimaryContainer),
                          cursorColor: scheme.onPrimaryContainer,
                          decoration: InputDecoration(
                            labelText: strings.contactDisplayName,
                            labelStyle: TextStyle(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                            helperText: strings.contactNameToDisplayHint,
                            helperMaxLines: 3,
                            filled: true,
                            fillColor: scheme.primaryContainer,
                            border: OutlineInputBorder(
                              borderSide: BorderSide(color: scheme.primary),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: scheme.primary),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ContactSurface(
                        padding: EdgeInsets.zero,
                        child: SwitchListTile(
                          key: const Key('allow-contact-resharing'),
                          value: _allowResharing,
                          title: Text(strings.contactAllowResharing),
                          subtitle: Text(strings.contactResharingLimit),
                          onChanged: (value) {
                            setState(() => _allowResharing = value);
                            _saveDraft();
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      _ContactSectionTitle(strings.contactFieldsHeading),
                      const SizedBox(height: 8),
                      for (final field in _coreFields) ...[
                        _fieldTile(context, field),
                        const SizedBox(height: 8),
                      ],
                      _fieldGroup(
                        context,
                        id: 'messaging',
                        title: strings.contactMessagingApps,
                        icon: Icons.chat_bubble_outline,
                        fields: _messagingFields,
                      ),
                      const SizedBox(height: 8),
                      _fieldGroup(
                        context,
                        id: 'social',
                        title: strings.contactSocialProfiles,
                        icon: Icons.people_outline,
                        fields: _socialFields,
                      ),
                      const SizedBox(height: 8),
                      _fieldGroup(
                        context,
                        id: 'other',
                        title: strings.contactOtherLinks,
                        icon: Icons.link,
                        fields: const [
                          ContactField.website,
                          ContactField.other,
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

AppBar _contactAppBar(
  BuildContext context,
  String title, {
  bool close = false,
}) {
  final theme = Theme.of(context);
  return AppBar(
    centerTitle: true,
    backgroundColor: theme.colorScheme.surfaceContainerLow,
    titleTextStyle: theme.textTheme.titleMedium,
    title: Text(title),
    leading: close ? const CloseButton() : const BackButton(),
    bottom: const PreferredSize(
      preferredSize: Size.fromHeight(1),
      child: Divider(height: 1),
    ),
  );
}

class _ContactSectionTitle extends StatelessWidget {
  const _ContactSectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      label: label,
      excludeSemantics: true,
      child: Text(
        label.toUpperCase(),
        style: theme.textTheme.labelMedium?.copyWith(
          letterSpacing: 0.8,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _ContactSurface extends StatelessWidget {
  const _ContactSurface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.emphasized = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: emphasized
          ? theme.colorScheme.primaryContainer
          : theme.brightness == Brightness.dark
          ? theme.colorScheme.surfaceContainerLow
          : theme.colorScheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: emphasized
              ? theme.colorScheme.primary
              : theme.colorScheme.outlineVariant,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

class _RecipientCard extends StatelessWidget {
  const _RecipientCard({
    required this.name,
    required this.fields,
    this.canCopy = false,
  });

  final String name;
  final Map<ContactField, String> fields;
  final bool canCopy;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return _ContactSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(name, style: theme.textTheme.headlineSmall),
          ),
          for (final entry in fields.entries) ...[
            const Divider(height: 16),
            Row(
              children: [
                ContactFieldMark(entry.key, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${contactFieldLabel(entry.key, strings)}: ${entry.value}',
                    style: StitchType.mono(theme.textTheme.bodyMedium),
                  ),
                ),
                if (canCopy)
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).copyButtonLabel,
                    onPressed: () => copyContactValue(context, entry.value),
                    icon: const Icon(Icons.copy_outlined),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ContactPreview extends StatefulWidget {
  const _ContactPreview({
    required this.name,
    required this.fields,
    this.allowResharing = false,
    this.forwarding = false,
  });
  final String name;
  final Map<ContactField, String> fields;
  final bool allowResharing;
  final bool forwarding;

  @override
  State<_ContactPreview> createState() => _ContactPreviewState();
}

class _ContactPreviewState extends State<_ContactPreview> {
  late bool _allowResharing = widget.allowResharing;

  List<Widget> _forwardingContent(
    BuildContext context,
    AppLocalizations strings,
    String card,
  ) {
    final theme = Theme.of(context);
    return [
      _ContactSurface(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            ContactQrDisplay(data: card, width: 212),
            const SizedBox(height: 8),
            Text(
              strings.contactScanOnOtherPhone,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      _ContactSurface(
        padding: EdgeInsets.zero,
        child: SwitchListTile(
          key: const Key('allow-further-contact-sharing'),
          value: _allowResharing,
          title: Text(strings.contactAllowFurtherSharing),
          subtitle: Text(
            strings.contactResharingLimit,
            style: theme.textTheme.bodySmall,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          onChanged: (value) => setState(() => _allowResharing = value),
        ),
      ),
      const SizedBox(height: 10),
      _ContactSurface(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(widget.name, style: theme.textTheme.titleMedium),
            ),
            for (final entry in widget.fields.entries)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ContactFieldMark(entry.key, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  '${contactFieldLabel(entry.key, strings)}: ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextSpan(text: entry.value),
                          ],
                        ),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final card = buildContactVCard(
      widget.name,
      widget.fields,
      allowResharing: _allowResharing,
    );
    return Scaffold(
      appBar: _contactAppBar(
        context,
        widget.forwarding ? strings.contactShareSaved : strings.contactQrTitle,
        close: true,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: widget.forwarding
                  ? _forwardingContent(context, strings, card)
                  : [
                      _ContactSurface(
                        child: Column(
                          children: [
                            ContactQrDisplay(data: card, width: 296),
                            const SizedBox(height: 12),
                            Text(
                              strings.contactScanOnOtherPhone,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              strings.contactShareWarning,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      _RecipientCard(
                        name: widget.name,
                        fields: widget.fields,
                        canCopy: true,
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () => copyContactValue(context, card),
                        icon: const Icon(Icons.copy),
                        label: Text(strings.contactCopy),
                      ),
                    ],
            ),
          ),
        ),
      ),
    );
  }
}

class ContactQrDisplay extends StatelessWidget {
  const ContactQrDisplay({super.key, required this.data, required this.width});
  final String? data;
  final double width;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: switch (data) {
              final String value => QrImageView(
                data: value,
                padding: const EdgeInsets.all(12),
                backgroundColor: Colors.white,
                semanticsLabel: s.contactQrLabel,
                errorStateBuilder: (_, _) => ColoredBox(
                  color: Colors.white,
                  child: Center(
                    child: Text(
                      s.contactQrUnavailable,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.black),
                    ),
                  ),
                ),
              ),
              null => DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.qr_code_2,
                  size: 78,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            },
          ),
        ),
      ),
    );
  }
}
