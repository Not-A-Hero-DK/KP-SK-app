import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';

enum ContactField { email, phone, discord }

String buildContactVCard(String name, Map<ContactField, String> visibleFields) {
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
    'END:VCARD',
    '',
  ].join('\r\n');
}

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

void openContactSharing(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const ContactShareScreen()));
}

class ContactShareScreen extends StatefulWidget {
  const ContactShareScreen({super.key});

  @override
  State<ContactShareScreen> createState() => _ContactShareScreenState();
}

String contactFieldLabel(ContactField field, AppLocalizations strings) =>
    switch (field) {
      ContactField.email => strings.email,
      ContactField.phone => strings.contactPhone,
      ContactField.discord => strings.contactDiscord,
    };

IconData contactFieldIcon(ContactField field) => switch (field) {
  ContactField.email => Icons.alternate_email,
  ContactField.phone => Icons.phone_outlined,
  ContactField.discord => Icons.forum_outlined,
};

class _ContactShareScreenState extends State<ContactShareScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _fields = {
    for (final field in ContactField.values) field: TextEditingController(),
  };
  final _selected = <ContactField>{};

  Map<ContactField, String> get _visibleFields => {
    for (final field in ContactField.values)
      if (_selected.contains(field) && _fields[field]!.text.trim().isNotEmpty)
        field: _fields[field]!.text.trim(),
  };

  @override
  void dispose() {
    _name.dispose();
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: _contactAppBar(context, strings.shareMyContact),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _ContactSurface(
                    emphasized: true,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.privacy_tip_outlined),
                        const SizedBox(width: 12),
                        Expanded(child: Text(strings.contactShareIntro)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _ContactSectionTitle(strings.contactFieldsHeading),
                  const SizedBox(height: 8),
                  _ContactSurface(
                    child: TextFormField(
                      controller: _name,
                      maxLength: 80,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: strings.contactDisplayName,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? strings.contactNameRequired
                          : null,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final field in ContactField.values) ...[
                    _ContactSurface(
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SwitchListTile(
                            secondary: Icon(
                              contactFieldIcon(field),
                              color: theme.colorScheme.primary,
                            ),
                            value: _selected.contains(field),
                            title: Text(contactFieldLabel(field, strings)),
                            onChanged: (value) => setState(() {
                              if (value) {
                                _selected.add(field);
                              } else {
                                _selected.remove(field);
                              }
                            }),
                          ),
                          if (_selected.contains(field))
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                              child: TextFormField(
                                controller: _fields[field],
                                maxLength: 100,
                                onChanged: (_) => setState(() {}),
                                keyboardType: switch (field) {
                                  ContactField.email =>
                                    TextInputType.emailAddress,
                                  ContactField.phone => TextInputType.phone,
                                  ContactField.discord => TextInputType.text,
                                },
                                decoration: InputDecoration(
                                  labelText: contactFieldLabel(field, strings),
                                  border: const OutlineInputBorder(),
                                ),
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                    ? strings.contactFieldRequired
                                    : null,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 16),
                  _ContactSectionTitle(strings.contactExactPreview),
                  const SizedBox(height: 8),
                  _RecipientCard(
                    name: _name.text.trim(),
                    fields: _visibleFields,
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _name.text.trim().isEmpty
                        ? null
                        : () {
                            if (!_form.currentState!.validate()) return;
                            final name = _name.text.trim();
                            final selected =
                                Map<ContactField, String>.unmodifiable(
                                  _visibleFields,
                                );
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => _ContactPreview(
                                  name: name,
                                  fields: selected,
                                ),
                              ),
                            );
                          },
                    icon: const Icon(Icons.qr_code),
                    label: Text(strings.contactShowQr),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ],
              ),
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
          Text(
            name.isEmpty ? strings.contactDisplayName : name,
            style: theme.textTheme.headlineSmall,
          ),
          for (final entry in fields.entries) ...[
            const Divider(height: 16),
            Row(
              children: [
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

class _ContactPreview extends StatelessWidget {
  const _ContactPreview({required this.name, required this.fields});
  final String name;
  final Map<ContactField, String> fields;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final card = buildContactVCard(name, fields);
    return Scaffold(
      appBar: _contactAppBar(context, strings.contactQrTitle, close: true),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _ContactSurface(
                  child: Column(
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 210),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: QrImageView(
                                data: card,
                                padding: const EdgeInsets.all(16),
                                backgroundColor: Colors.white,
                                semanticsLabel: strings.contactQrLabel,
                                errorStateBuilder: (context, error) =>
                                    ColoredBox(
                                      color: Colors.white,
                                      child: Center(
                                        child: Text(
                                          strings.contactQrUnavailable,
                                          style: const TextStyle(
                                            color: Colors.black,
                                          ),
                                        ),
                                      ),
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        strings.contactShareWarning,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _ContactSectionTitle(strings.contactRecipientView),
                const SizedBox(height: 8),
                _RecipientCard(name: name, fields: fields, canCopy: true),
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
