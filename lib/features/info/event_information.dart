part of 'information_screen.dart';

/// Both Today and More open the same inbox. Its opt-in lives in Settings.
void openEventUpdates(BuildContext context) =>
    _open(context, const _EventUpdatesScreen());

class _EventUpdatesScreen extends StatefulWidget {
  const _EventUpdatesScreen();

  @override
  State<_EventUpdatesScreen> createState() => _EventUpdatesScreenState();
}

class _EventUpdatesScreenState extends State<_EventUpdatesScreen> {
  PushNotificationsController? _inbox;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = PushNotificationsScope.of(context);
    if (identical(next, _inbox)) return;
    _inbox?.closeInbox();
    _inbox = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(next, _inbox)) next?.openInbox();
    });
  }

  @override
  void dispose() {
    _inbox?.closeInbox();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final inbox = _inbox;
    final recent = inbox?.recent ?? const <PushUpdate>[];
    return _MoreDetail(
      title: s.guideEventUpdates,
      children: [
        if (recent.isEmpty)
          _AboutPanel(
            children: [
              Icon(
                Icons.notifications_none,
                size: 36,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                inbox == null ? s.guideEventUpdatesPending : s.guidePushEmpty,
                style: theme.textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        for (final update in recent) ...[
          _AboutPanel(
            children: [
              if (update.title.isNotEmpty)
                Text(update.title, style: theme.textTheme.titleMedium),
              if (update.body.isNotEmpty)
                Text(update.body, style: theme.textTheme.bodyMedium),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _DeskScreen extends StatelessWidget {
  const _DeskScreen();

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return _MoreDetail(
      title: s.guideInformationDeskFaq,
      trailing: _GuideHeaderLink(
        source: _faqSource,
        label: s.guideOfficialFaq,
        linkKey: const Key('information-desk-faq-link'),
      ),
      children: [
        _AboutPanel(
          children: [
            Text(s.guideInformationDesk, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            const _GuideEmailActions(
              address: _organiserEmail,
              emailKey: Key('information-desk-email'),
              copyKey: Key('information-desk-copy'),
            ),
            const SizedBox(height: 8),
            Text(s.guideDeskIntro, style: theme.textTheme.bodyLarge),
          ],
        ),
        const SizedBox(height: 20),
        Text(s.guideFaqLanguageNote, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        _FaqGroup(
          title: s.guideFaqOnSite,
          questions: [
            (s.venueWifiQuestion, venueWifiDetails(s)),
            ..._onSiteFaq,
          ],
        ),
        const SizedBox(height: 16),
        _FaqGroup(title: s.guideFaqStay, questions: _stayFaq),
        const SizedBox(height: 16),
        _FaqGroup(title: s.guideFaqTickets, questions: _ticketFaq),
      ],
    );
  }
}

class _OrganisersScreen extends StatelessWidget {
  const _OrganisersScreen();

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return _MoreDetail(
      title: s.guideOrganisers,
      trailing: _GuideHeaderLink(
        source: _contactsSource,
        label: s.contactWebsite,
        linkKey: const Key('organizers-website-link'),
      ),
      children: [
        Text(s.guideOrganisersIntro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
        _AboutPanel(
          children: [
            Text(s.guideGeneralContact, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const _GuideEmailActions(
              address: _organiserEmail,
              emailKey: Key('organizers-info-email'),
              copyKey: Key('organizers-info-copy'),
            ),
            const SizedBox(height: 12),
            Text(s.guideProgrammeContact, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const _GuideEmailActions(
              address: _programmeEmail,
              emailKey: Key('organizers-content-email'),
              copyKey: Key('organizers-content-copy'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _MoreSectionHeading(s.guideOrganiserCredits),
        const SizedBox(height: 8),
        _ExpansionGroup(
          children: [
            _Credits(title: s.guideBridgeOfficers, records: _bridge),
            _Credits(title: s.guideSectorOfficers, records: _sectorOfficers),
            ListTile(
              key: const Key('full-organizer-credits-link'),
              title: Text(s.guideOfficialOrganisers),
              leading: const Icon(Icons.open_in_new),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  _launchGuideLink(context, Uri.parse(_organisersSource)),
            ),
          ],
        ),
      ],
    );
  }
}

class _MoreSectionHeading extends StatelessWidget {
  const _MoreSectionHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
  );
}

class _FaqGroup extends StatelessWidget {
  const _FaqGroup({required this.title, required this.questions});

  final String title;
  final List<(String, String)> questions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _MoreSectionHeading(title),
      const SizedBox(height: 8),
      _ExpansionGroup(
        children: [
          for (final (question, answer) in questions)
            ExpansionTile(
              title: Text(question),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(answer),
                ),
              ],
            ),
        ],
      ),
    ],
  );
}

class _Credits extends StatelessWidget {
  const _Credits({required this.title, required this.records});

  final String title;
  final List<(String, String)> records;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(title, style: Theme.of(context).textTheme.titleMedium),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    childrenPadding: const EdgeInsetsDirectional.fromSTEB(0, 0, 16, 4),
    children: [
      for (final (heading, details) in records)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(heading, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(details),
            ],
          ),
        ),
    ],
  );
}

class _ExpansionGroup extends StatelessWidget {
  const _ExpansionGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Material(
      color: c.brightness == Brightness.dark
          ? c.surfaceContainerLow
          : c.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: c.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: Column(
          children: [
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0) Divider(color: c.outlineVariant, height: 1),
              children[index],
            ],
          ],
        ),
      ),
    );
  }
}

class _MoreDetail extends StatelessWidget {
  const _MoreDetail({
    required this.title,
    required this.children,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        GuidePageHeader(title: title, trailing: trailing),
        Expanded(
          child: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
