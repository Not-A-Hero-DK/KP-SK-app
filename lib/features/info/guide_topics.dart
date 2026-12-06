part of 'information_screen.dart';

enum _OfflineTopic { meals, accessibility }

class _Topic {
  const _Topic(
    this.title,
    this.icon,
    this.details,
    this.source, {
    this.email,
    this.offline,
  });

  final String title;
  final IconData icon;
  final String details;
  final String? source;
  final String? email;
  final _OfflineTopic? offline;
}

List<_Topic> _guideTopics(AppLocalizations s) => [
  _Topic(
    s.guideMeals,
    Icons.restaurant_outlined,
    s.guideMealsDetails,
    _practicalSource,
    offline: _OfflineTopic.meals,
  ),
  _Topic(
    s.guideAccessibility,
    Icons.accessible_forward,
    s.guideAccessibilityDetails,
    _practicalSource,
    offline: _OfflineTopic.accessibility,
  ),
];

_Entry _topicEntry(BuildContext context, _Topic topic) =>
    _Entry(topic.icon, topic.title, onTap: () => _openTopic(context, topic));

void _open(BuildContext context, Widget page) =>
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (context) => page));

void _openMaps(BuildContext context) => _open(context, const VenueMapsScreen());

void _openTopic(BuildContext context, _Topic topic) {
  _open(
    context,
    topic.offline == null
        ? _TopicScreen(topic: topic)
        : _OfflineGuideScreen(topic: topic),
  );
}

class _TopicScreen extends StatelessWidget {
  const _TopicScreen({required this.topic});

  final _Topic topic;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(topic.title),
        backgroundColor: theme.colorScheme.surfaceContainerLow,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              children: [
                Text(topic.details, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 20),
                if (topic.email case final email?)
                  _LinkLine(
                    label: email,
                    uri: Uri(scheme: 'mailto', path: email),
                    copyLabel: s.guideCopyEmail,
                    copyValue: email,
                  ),
                if (topic.source case final source?)
                  _LinkLine(
                    label: source == _safetySource
                        ? s.guideSafetyPolicies
                        : source,
                    uri: Uri.parse(source),
                    copyLabel: s.guideCopySource,
                    copyValue: source,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflineGuideScreen extends StatelessWidget {
  const _OfflineGuideScreen({required this.topic});

  final _Topic topic;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    final meals = topic.offline == _OfflineTopic.meals;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colours.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: colours.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  const BackButton(),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Semantics(
                        header: true,
                        child: Text(
                          topic.title,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                    ),
                  ),
                  if (topic.source case final source?)
                    IconButton(
                      key: const Key('offline-guide-official-website'),
                      tooltip: s.guideOfflineWebsite,
                      onPressed: () =>
                          _launchGuideLink(context, Uri.parse(source)),
                      icon: const Icon(Icons.open_in_new),
                    ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: [
                      Text(
                        s.guideOfflineCheckUpdates,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colours.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (meals) ...[
                        _MealSchedule(strings: s),
                        const SizedBox(height: 12),
                        _OfflineGuideCard(
                          heading: s.guideOfflineDietaryTitle,
                          icon: Icons.eco_outlined,
                          paragraphs: [s.guideOfflineDietaryDetails],
                        ),
                        const SizedBox(height: 12),
                        _OfflineGuideCard(
                          heading: s.guideOfflineVenueTitle,
                          icon: Icons.restaurant_outlined,
                          paragraphs: [s.guideOfflineVenueDetails],
                        ),
                      ] else ...[
                        _OfflineGuideCard(
                          heading: s.guideOfflineMobilityTitle,
                          icon: Icons.accessible_forward,
                          paragraphs: [
                            s.guideOfflineMobilityDetails,
                            s.guideOfflineMobilityDistances,
                          ],
                        ),
                        const SizedBox(height: 12),
                        _OfflineGuideCard(
                          heading: s.guideOfflineNoiseTitle,
                          icon: Icons.volume_off_outlined,
                          paragraphs: [s.guideOfflineNoiseDetails],
                        ),
                        const SizedBox(height: 12),
                        _OfflineGuideCard(
                          heading: s.guideOfflineVenueTitle,
                          icon: Icons.restaurant_outlined,
                          paragraphs: [
                            s.guideOfflineVenueDetails,
                            s.guideOfflineSobrietyDetails,
                          ],
                        ),
                        const SizedBox(height: 12),
                        _OfflineGuideCard(
                          heading: s.guideOfflineShowersTitle,
                          icon: Icons.shower_outlined,
                          paragraphs: [s.guideOfflineShowersDetails],
                        ),
                        const SizedBox(height: 12),
                        _OfflineGuideCard(
                          heading: s.guideOfflineAccessQuestionsTitle,
                          icon: Icons.help_outline,
                          paragraphs: [s.guideOfflineAccessQuestionsDetails],
                          child: _mailLink(context, _organiserEmail),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Factual offline snapshot of the organisers’ Travel and venue page,
/// checked 2026-12-06. These are not test or live programme fixture times.
class _MealSchedule extends StatelessWidget {
  const _MealSchedule({required this.strings});

  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final times = [
      (strings.guideOfflineBreakfast, '08:00–10:00'),
      (strings.guideOfflineSundayBreakfast, '09:00–11:00'),
      (strings.guideOfflineLunch, '12:00–14:00'),
      (strings.guideOfflineDinner, '18:00–20:00'),
    ];
    return _OfflineGuideCard(
      heading: strings.guideOfflineMealSchedule,
      icon: Icons.schedule_outlined,
      paragraphs: [strings.guideOfflineMealsTimeAndPlace],
      child: Column(
        children: [
          for (final (label, time) in times) ...[
            Divider(height: 16, color: theme.colorScheme.outlineVariant),
            LayoutBuilder(
              builder: (context, constraints) {
                final labelText = Text(
                  label,
                  style: theme.textTheme.titleSmall,
                );
                final timeText = Text(
                  time,
                  style: StitchType.mono(theme.textTheme.titleSmall),
                );
                if (constraints.maxWidth < 245 ||
                    MediaQuery.textScalerOf(context).scale(14) > 20) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [labelText, const SizedBox(height: 4), timeText],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: labelText),
                    const SizedBox(width: 12),
                    timeText,
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _OfflineGuideCard extends StatelessWidget {
  const _OfflineGuideCard({
    required this.heading,
    required this.icon,
    required this.paragraphs,
    this.child,
  });

  final String heading;
  final IconData icon;
  final List<String> paragraphs;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _AboutPanel(
      children: [
        Row(
          children: [
            Icon(icon, size: 22, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(heading, style: theme.textTheme.titleMedium),
              ),
            ),
          ],
        ),
        for (final paragraph in paragraphs) ...[
          const SizedBox(height: 8),
          Text(paragraph, style: theme.textTheme.bodyMedium),
        ],
        if (child case final extra?) ...[const SizedBox(height: 8), extra],
      ],
    );
  }
}

Future<void> _launchGuideLink(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: uri.scheme == 'mailto' ? '_self' : '_blank',
    )) {
      return;
    }
  } catch (_) {
    // The device may not have an app registered to handle this link.
  }
  if (context.mounted) {
    final s = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(s.guideOpenLinkFailed)));
  }
}

class _LinkLine extends StatelessWidget {
  const _LinkLine({
    required this.label,
    required this.uri,
    required this.copyLabel,
    required this.copyValue,
    this.compact = false,
  });

  final String label;
  final Uri uri;
  final String copyLabel;
  final String copyValue;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Flexible(
            fit: compact ? FlexFit.loose : FlexFit.tight,
            child: Align(
              widthFactor: compact ? 1 : null,
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => _launchGuideLink(context, uri),
                child: Text(
                  label,
                  style: const TextStyle(decoration: TextDecoration.underline),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: copyLabel,
            iconSize: compact ? 18 : null,
            onPressed: () async {
              String message;
              try {
                await Clipboard.setData(ClipboardData(text: copyValue));
                message = s.guideCopied;
              } catch (_) {
                message = s.guideCopyFailed;
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(message)));
              }
            },
            icon: const Icon(Icons.copy_outlined),
          ),
        ],
      ),
    );
  }
}
