part of 'information_screen.dart';

enum _GuideTopic { meals, accessibility, safetyHosts, quietSpaces }

_Entry _topicEntry(BuildContext context, _GuideTopic topic) {
  final s = AppLocalizations.of(context)!;
  final (title, icon, page) = switch (topic) {
    _GuideTopic.meals => (
      s.guideMeals,
      Icons.restaurant_outlined,
      const _OfflineGuideScreen(meals: true),
    ),
    _GuideTopic.accessibility => (
      s.guideAccessibility,
      Icons.accessible_forward,
      const _OfflineGuideScreen(meals: false),
    ),
    _GuideTopic.safetyHosts => (
      s.guideSafetyHosts,
      Icons.health_and_safety_outlined,
      const _SafetyHostsScreen(),
    ),
    _GuideTopic.quietSpaces => (
      s.guideQuietSpaces,
      Icons.volume_off_outlined,
      const _QuietSpacesScreen(),
    ),
  };
  return _Entry(icon, title, onTap: () => _open(context, page));
}

void _open(BuildContext context, Widget page) =>
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (context) => page));

void _openMaps(BuildContext context) => _open(context, const VenueMapsScreen());

class _GuideDetailPage extends StatelessWidget {
  const _GuideDetailPage({
    required this.title,
    required this.cards,
    this.website,
    this.websiteLabel,
    this.websiteKey,
  });

  final String title;
  final String? website;
  final String? websiteLabel;
  final Key? websiteKey;
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          GuidePageHeader(
            title: title,
            trailing: website == null
                ? null
                : _GuideHeaderLink(
                    source: website!,
                    label:
                        websiteLabel ??
                        AppLocalizations.of(context)!.contactWebsite,
                    linkKey:
                        websiteKey ??
                        const Key('offline-guide-official-website'),
                  ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    itemCount: cards.length,
                    itemBuilder: (_, index) => cards[index],
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideHeaderLink extends StatelessWidget {
  const _GuideHeaderLink({
    required this.source,
    required this.label,
    required this.linkKey,
  });

  final String source;
  final String label;
  final Key linkKey;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: AppLocalizations.of(context)!.guideOfflineWebsite,
    child: TextButton.icon(
      key: linkKey,
      onPressed: () => _launchGuideLink(context, Uri.parse(source)),
      style: TextButton.styleFrom(
        foregroundColor: guideHeaderBrandOf(context).white,
        minimumSize: _guideActionSize,
      ),
      icon: const Icon(Icons.open_in_new),
      label: Text(label),
    ),
  );
}

class _OfflineGuideScreen extends StatelessWidget {
  const _OfflineGuideScreen({required this.meals});

  final bool meals;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return _GuideDetailPage(
      title: meals ? s.guideMeals : s.guideAccessibility,
      website: _practicalSource,
      cards: meals
          ? [
              _MealSchedule(strings: s),
              _OfflineGuideCard(
                heading: s.guideOfflineDietaryTitle,
                icon: Icons.eco_outlined,
                paragraphs: [s.guideOfflineDietaryDetails],
              ),
              _OfflineGuideCard(
                heading: s.guideOfflineVenueTitle,
                icon: Icons.restaurant_outlined,
                paragraphs: [s.guideOfflineVenueDetails],
              ),
            ]
          : [
              _OfflineGuideCard(
                heading: s.guideOfflineMobilityTitle,
                icon: Icons.accessible_forward,
                paragraphs: [
                  s.guideOfflineMobilityDetails,
                  s.guideOfflineMobilityDistances,
                ],
              ),
              _OfflineGuideCard(
                heading: s.guideOfflineNoiseTitle,
                icon: Icons.volume_off_outlined,
                paragraphs: [s.guideOfflineNoiseDetails],
              ),
              _OfflineGuideCard(
                heading: s.guideOfflineVenueTitle,
                icon: Icons.restaurant_outlined,
                paragraphs: [
                  s.guideOfflineVenueDetails,
                  s.guideOfflineSobrietyDetails,
                ],
              ),
              _OfflineGuideCard(
                heading: s.guideOfflineShowersTitle,
                icon: Icons.shower_outlined,
                paragraphs: [s.guideOfflineShowersDetails],
              ),
              _OfflineGuideCard(
                heading: s.guideOfflineAccessQuestionsTitle,
                icon: Icons.help_outline,
                paragraphs: [s.guideOfflineAccessQuestionsDetails],
                child: const _GuideEmailActions(
                  address: _organiserEmail,
                  emailKey: Key('accessibility-contact-email'),
                  copyKey: Key('accessibility-contact-copy'),
                ),
              ),
            ],
    );
  }
}

const _guideActionSize = Size(48, 48);

ButtonStyle _guidePrimaryActionStyle(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  final brand = guideHeaderBrandOf(context);
  return FilledButton.styleFrom(
    backgroundColor: colors.brightness == Brightness.dark
        ? brand.blue
        : brand.navy,
    foregroundColor: brand.white,
    minimumSize: _guideActionSize,
  );
}

// Offline summary of the official safety guidance at _safetySource.
// Locations and opening hours are intentionally omitted until confirmed.
class _SafetyHostsScreen extends StatelessWidget {
  const _SafetyHostsScreen();

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return _GuideDetailPage(
      title: s.guideSafetyHosts,
      website: _safetySource,
      websiteLabel: s.guideSafetyPolicies,
      websiteKey: const Key('safety-policies-link'),
      cards: [
        _OfflineGuideCard(
          heading: s.guideSafetyContactTitle,
          icon: Icons.health_and_safety_outlined,
          highlighted: true,
          child: const _GuideEmailActions(
            address: _safetyEmail,
            emailKey: Key('safety-contact-email'),
            copyKey: Key('safety-contact-copy'),
          ),
        ),
        _OfflineGuideCard(
          heading: s.guideSafetySupportTitle,
          icon: Icons.favorite_border,
          paragraphs: [s.guideSafetyHostsDetails, s.guideSafetyHostsBoundaries],
        ),
      ],
    );
  }
}

class _QuietSpacesScreen extends StatelessWidget {
  const _QuietSpacesScreen();

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return _GuideDetailPage(
      title: s.guideQuietSpaces,
      website: _practicalSource,
      cards: [
        _OfflineGuideCard(
          heading: s.guideQuietLoungeTitle,
          icon: Icons.volume_off_outlined,
          highlighted: true,
          paragraphs: [s.guideQuietSpacesDetails],
        ),
        _OfflineGuideCard(
          heading: s.guideQuietSleepingTitle,
          icon: Icons.bed_outlined,
          paragraphs: [s.guideQuietSleepingDetails],
        ),
        _OfflineGuideCard(
          heading: s.guideSafetySupportTitle,
          icon: Icons.favorite_border,
          paragraphs: [s.guideQuietSupportDetails],
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('quiet-spaces-safety-hosts'),
              style: OutlinedButton.styleFrom(minimumSize: _guideActionSize),
              onPressed: () => _open(context, const _SafetyHostsScreen()),
              icon: const Icon(Icons.health_and_safety_outlined),
              label: Text(s.guideSafetyHosts),
            ),
          ),
        ),
      ],
    );
  }
}

/// Factual offline snapshot of the organizers' Travel and venue page.
/// These are not test or live program fixture times.
class _MealSchedule extends StatelessWidget {
  const _MealSchedule({required this.strings});

  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _OfflineGuideCard(
      heading: strings.guideOfflineMealSchedule,
      icon: Icons.schedule_outlined,
      highlighted: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 16, color: colors.outlineVariant),
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MealTimeRow(strings.guideOfflineBreakfast, '08:00–10:00'),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: _MealTimeRow(
                    strings.guideMealsSunday,
                    '09:00–11:00',
                    secondary: true,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 16, color: colors.outlineVariant),
          MergeSemantics(
            child: _MealTimeRow(strings.guideOfflineLunch, '12:00–14:00'),
          ),
          Divider(height: 16, color: colors.outlineVariant),
          MergeSemantics(
            child: _MealTimeRow(strings.guideOfflineDinner, '18:00–20:00'),
          ),
        ],
      ),
    );
  }
}

class _MealTimeRow extends StatelessWidget {
  const _MealTimeRow(this.label, this.time, {this.secondary = false});

  final String label;
  final String time;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelText = Text(
      label,
      style: secondary
          ? theme.textTheme.bodyMedium
          : theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );
    final timeText = Text(
      time,
      style: StitchType.mono(theme.textTheme.titleSmall),
      textDirection: TextDirection.ltr,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 220 ||
            MediaQuery.textScalerOf(context).scale(14) > 22) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [labelText, const SizedBox(height: 2), timeText],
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
    );
  }
}

class _OfflineGuideCard extends StatelessWidget {
  const _OfflineGuideCard({
    required this.heading,
    required this.icon,
    this.paragraphs = const [],
    this.child,
    this.highlighted = false,
  });

  final String heading;
  final IconData icon;
  final List<String> paragraphs;
  final Widget? child;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _AboutPanel(
      highlighted: highlighted,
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

Future<void> _copyGuideValue(BuildContext context, String value) async {
  final s = AppLocalizations.of(context)!;
  String message;
  try {
    await Clipboard.setData(ClipboardData(text: value));
    message = s.guideCopied;
  } catch (_) {
    message = s.guideCopyFailed;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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

/// An email address that can either be opened or copied independently.
class _GuideEmailActions extends StatelessWidget {
  const _GuideEmailActions({
    required this.address,
    required this.emailKey,
    required this.copyKey,
  });

  final String address;
  final Key emailKey;
  final Key copyKey;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            key: emailKey,
            onPressed: () =>
                _launchGuideLink(context, Uri(scheme: 'mailto', path: address)),
            style: _guidePrimaryActionStyle(context).copyWith(
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              ),
            ),
            icon: const Icon(Icons.mail_outline),
            label: Text(address, textAlign: TextAlign.center),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          key: copyKey,
          tooltip: s.guideCopyEmail,
          style: IconButton.styleFrom(minimumSize: _guideActionSize),
          onPressed: () => _copyGuideValue(context, address),
          icon: const Icon(Icons.copy_outlined),
        ),
      ],
    );
  }
}
