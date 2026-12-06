part of 'information_screen.dart';

class _Topic {
  const _Topic(
    this.title,
    this.icon,
    this.details,
    this.source, {
    this.email,
    this.hint,
    this.accent = false,
    this.external = false,
  });

  final String title;
  final IconData icon;
  final String details;
  final String source;
  final String? email;
  final String? hint;
  final bool accent;
  final bool external;

  bool matches(String query) =>
      [title, details, ?email, ?hint].join(' ').toLowerCase().contains(query);
}

List<_Topic> _guideTopics(AppLocalizations s) => [
  _Topic(
    s.guideSafety,
    Icons.health_and_safety_outlined,
    s.guideSafetyDetails,
    _safetySource,
    email: _safetyEmail,
    accent: true,
  ),
  _Topic(
    s.guideTravel,
    Icons.train_outlined,
    s.guideTravelDetails,
    _practicalSource,
    hint: s.venueAddress,
    external: true,
  ),
  _Topic(
    s.guideMeals,
    Icons.restaurant_outlined,
    s.guideMealsDetails,
    _practicalSource,
  ),
  _Topic(
    s.guideAccessibility,
    Icons.accessible_forward,
    s.guideAccessibilityDetails,
    _practicalSource,
    email: _organiserEmail,
  ),
  _Topic(
    s.guideFaq,
    Icons.help_outline,
    s.guideFaqDetails,
    _faqSource,
    email: _organiserEmail,
  ),
];

_Entry _topicEntry(
  BuildContext context,
  _Topic topic, {
  String? title,
  String? subtitle,
}) => _Entry(
  topic.icon,
  title ?? topic.title,
  subtitle: subtitle,
  hint: [topic.details, ?topic.hint].join(' '),
  accent: topic.accent,
  external: topic.external,
  onTap: () => topic.external
      ? _launchGuideLink(context, Uri.parse(topic.source))
      : _openTopic(context, topic),
);

void _open(BuildContext context, Widget page) =>
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (context) => page));

void _openMaps(BuildContext context) => _open(context, const VenueMapsScreen());

void _openTopic(BuildContext context, _Topic topic) {
  _open(context, _TopicScreen(topic: topic));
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
            _LinkLine(
              label: topic.source == _safetySource
                  ? s.guideSafetyPolicies
                  : topic.source,
              uri: Uri.parse(topic.source),
              copyLabel: s.guideCopySource,
              copyValue: topic.source,
            ),
          ],
        ),
      ),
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
  });

  final String label;
  final Uri uri;
  final String copyLabel;
  final String copyValue;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Align(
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
