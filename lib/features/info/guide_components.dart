part of 'information_screen.dart';

class _Entry {
  const _Entry(
    this.icon,
    this.title, {
    this.key,
    this.accent = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final Key? key;
  final bool accent;
  final VoidCallback? onTap;
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.entries});

  final String title;
  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
      ),
      const SizedBox(height: 8),
      _EntryGroup(entries: entries),
    ],
  );
}

class _EntryGroup extends StatelessWidget {
  const _EntryGroup({required this.entries});

  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.brightness == Brightness.dark
          ? c.surfaceContainerLow
          : c.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: c.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) Divider(color: c.outlineVariant, height: 1),
            _EntryTile(key: entries[i].key, entry: entries[i]),
          ],
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({super.key, required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return InkWell(
      onTap: entry.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                entry.icon,
                color: entry.accent ? c.primary : c.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(entry.title, style: theme.textTheme.titleMedium),
              ),
              if (entry.onTap != null)
                Icon(Icons.chevron_right, color: c.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _SafetyBanner extends StatelessWidget {
  const _SafetyBanner({required this.title, required this.entries});

  final String title;
  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roles = theme.colorScheme;
    return Material(
      color: roles.primaryContainer,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: roles.primary),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: roles.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, box) {
                final scaler = MediaQuery.textScalerOf(context);
                // Each horizontal card leaves room for padding and both
                // icons. Stack if a long word would otherwise split in two.
                final labelWidth = (box.maxWidth - 8) / 2 - 67;
                bool canFitWords(_Entry entry) => entry.title
                    .split(RegExp(r'\s+'))
                    .every(
                      (word) =>
                          TextPainter.computeWidth(
                            text: TextSpan(
                              text: word,
                              style: theme.textTheme.labelLarge,
                            ),
                            textDirection: Directionality.of(context),
                            textScaler: scaler,
                          ) <=
                          labelWidth,
                    );
                final horizontal =
                    entries.length == 2 &&
                    box.maxWidth >= 290 &&
                    scaler.scale(16) <= 21 &&
                    entries.every(canFitWords);
                final actions = [
                  for (final entry in entries) _SafetyAction(entry: entry),
                ];
                return horizontal
                    ? IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: actions.first),
                            const SizedBox(width: 8),
                            Expanded(child: actions.last),
                          ],
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (
                            var index = 0;
                            index < actions.length;
                            index++
                          ) ...[
                            if (index > 0) const SizedBox(height: 8),
                            actions[index],
                          ],
                        ],
                      );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyAction extends StatelessWidget {
  const _SafetyAction({required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roles = theme.colorScheme;
    return Material(
      color: roles.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: roles.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: InkWell(
        onTap: entry.onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(entry.icon, size: 20, color: roles.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(entry.title, style: theme.textTheme.labelLarge),
                ),
                const SizedBox(width: 3),
                Icon(
                  Icons.chevron_right,
                  size: 16,
                  color: roles.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AboutConferenceScreen extends StatefulWidget {
  const AboutConferenceScreen({super.key});

  @override
  State<AboutConferenceScreen> createState() => _AboutConferenceScreenState();
}

class _AboutConferenceScreenState extends State<AboutConferenceScreen> {
  late final Future<String?> _version = _loadInstalledAppVersion();

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Scaffold(
      appBar: guideAppBar(
        context,
        title: Text(s.guideAbout),
        actions: [
          IconButton(
            key: const Key('about-app-website'),
            tooltip: s.guideAppWebsite,
            onPressed: () => _launchGuideLink(
              context,
              Uri.https('notahero.dk', '/apps/knudepunkt'),
            ),
            icon: const Icon(Icons.open_in_new),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              children: [
                _AboutPanel(
                  highlighted: true,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            Icons.rocket_launch_outlined,
                            color: c.primary,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  'Knudepunkt App',
                                  style: theme.textTheme.headlineSmall,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                s.guideEdition,
                                style: theme.textTheme.bodyMedium,
                              ),
                              FutureBuilder<String?>(
                                future: _version,
                                builder: (context, snapshot) {
                                  final version = snapshot.data;
                                  if (version == null) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      '${s.guideAppVersion} $version',
                                      style: StitchType.mono(
                                        theme.textTheme.labelMedium,
                                      ).copyWith(color: c.onSurfaceVariant),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _AboutPanel(
                  key: const Key('about-developer-credit'),
                  children: [
                    Row(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: c.outlineVariant),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: SvgPicture.asset(
                              'assets/brand/not-a-hero.svg',
                              key: const Key('not-a-hero-logo'),
                              width: 30,
                              height: 34,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  s.developmentCredit,
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              Text(
                                'Mads Heimdal Thy',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.guideAboutIndependent,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _AboutPanel(
                  key: const Key('about-organizer-contact'),
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        s.guideEventContacts,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.guideAboutOrganizerQuestions,
                      style: theme.textTheme.bodyMedium,
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: () =>
                            _open(context, const _OrganisersScreen()),
                        child: Text(s.guideOrganisers),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _AboutPanel(
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        s.guideFeedbackSection,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const AppFeedbackEntry(),
                    Text(s.guideFeedbackIntro),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.brightness == Brightness.dark
                            ? ConferenceBrand.kp27.blue
                            : ConferenceBrand.kp27.navy,
                        foregroundColor: ConferenceBrand.kp27.white,
                      ),
                      onPressed: () =>
                          _launchGuideLink(context, _developerFeedbackEmail()),
                      icon: const Icon(Icons.mail_outline),
                      label: Text(s.guideFeedback),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: () => showLicensePage(
                      context: context,
                      applicationName: s.appTitle,
                    ),
                    child: Text(s.guideLicences),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AboutPanel extends StatelessWidget {
  const _AboutPanel({
    super.key,
    required this.children,
    this.highlighted = false,
  });

  final List<Widget> children;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highlighted ? c.surfaceContainerHigh : c.surfaceContainerLow,
        border: Border.all(color: c.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}
