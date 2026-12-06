part of 'information_screen.dart';

/// Both Today and More open the same screen. Delivery is not yet connected.
void openEventUpdates(BuildContext context) =>
    _open(context, const _EventUpdatesScreen());

class _EventUpdatesScreen extends StatelessWidget {
  const _EventUpdatesScreen();

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return _MoreDetail(
      title: s.guideEventUpdates,
      children: [
        _AboutPanel(
          children: [
            Icon(
              Icons.notifications_none,
              size: 36,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              s.guideEventUpdatesPending,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
          ],
        ),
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
      children: [
        _AboutPanel(
          children: [
            Text(s.guideInformationDesk, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(s.guideDeskIntro, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            _mailLink(context, _organiserEmail),
          ],
        ),
        const SizedBox(height: 20),
        Text(s.guideFaqLanguageNote, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        _FaqGroup(title: s.guideFaqOnSite, questions: _onSiteFaq),
        const SizedBox(height: 16),
        _FaqGroup(title: s.guideFaqStay, questions: _stayFaq),
        const SizedBox(height: 16),
        _FaqGroup(title: s.guideFaqTickets, questions: _ticketFaq),
        const SizedBox(height: 16),
        _externalSource(context, s.guideOfficialFaq, _faqSource),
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
      children: [
        Text(s.guideOrganisersIntro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
        _AboutPanel(
          children: [
            Text(s.guideGeneralContact, style: theme.textTheme.titleMedium),
            _mailLink(context, _organiserEmail),
            Text(s.guideProgrammeContact, style: theme.textTheme.titleMedium),
            _mailLink(context, _programmeEmail),
            _externalSource(context, s.guideOfficialContacts, _contactsSource),
          ],
        ),
        const SizedBox(height: 20),
        _MoreSectionHeading(s.guideOrganiserCredits),
        const SizedBox(height: 8),
        _ExpansionGroup(
          children: [
            _Credits(title: s.guideBridgeOfficers, records: _bridge),
            _Credits(title: s.guideSectorOfficers, records: _sectorOfficers),
            _Credits(title: s.guideCrew, records: _crew),
          ],
        ),
        const SizedBox(height: 16),
        _externalSource(context, s.guideOfficialOrganisers, _organisersSource),
      ],
    );
  }
}

Widget _mailLink(BuildContext context, String address) => _LinkLine(
  label: address,
  uri: Uri(scheme: 'mailto', path: address),
  copyLabel: AppLocalizations.of(context)!.guideCopyEmail,
  copyValue: address,
);

Widget _externalSource(BuildContext context, String label, String source) =>
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        onPressed: () => _launchGuideLink(context, Uri.parse(source)),
        icon: const Icon(Icons.open_in_new, size: 16),
        label: Text(label),
      ),
    );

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
    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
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
  const _MoreDetail({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      // Let the page title wrap at large text sizes, independently of Back.
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}
