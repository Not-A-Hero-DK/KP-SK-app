import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../book/book_screen.dart';
import '../programme/programme.dart';
import '../venue/venue_maps_screen.dart';

part 'offline_status_screen.dart';
part 'guide_components.dart';
part 'guide_topics.dart';

const _dsbSource = 'https://www.dsb.dk/en';
const _practicalSource = 'https://knudepunkt27.dk/practical-info/';
const _safetySource = 'https://knudepunkt27.dk/safety-and-policies/';
const _faqSource = 'https://knudepunkt27.dk/faqs/';
const _organiserEmail = 'info@knudepunkt27.dk';
const _safetyEmail = 'safe@knudepunkt27.dk';

class InformationScreen extends StatefulWidget {
  const InformationScreen({
    super.key,
    required this.onSettings,
    required this.onOffline,
  });

  final VoidCallback onSettings;
  final VoidCallback onOffline;

  @override
  State<InformationScreen> createState() => _InformationScreenState();
}

class _InformationScreenState extends State<InformationScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final topics = _guideTopics(s);
    final safety = topics.first;
    final practicalGuide = _Entry(
      Icons.menu_book_outlined,
      s.guideTitle,
      onTap: () =>
          _open(context, PracticalGuideScreen(onOffline: widget.onOffline)),
    );
    final offline = _Entry(
      Icons.offline_pin_outlined,
      s.offlineGuideTitle,
      onTap: widget.onOffline,
    );
    final travel = _topicEntry(context, topics[1]);
    final contacts = [
      _topicEntry(
        context,
        safety,
        title: s.guideSafetyTeam,
        subtitle: _safetyEmail,
      ),
      _Entry(
        Icons.mail_outline,
        s.guideOrganisers,
        subtitle: _organiserEmail,
        onTap: () => _openTopic(context, topics.last),
      ),
    ];
    bool contains(String value) => value.toLowerCase().contains(_query);
    final showGuide = practicalGuide.matches(_query);
    final showTravel = travel.matches(_query);
    final showOffline = offline.matches(_query);
    final filteredContacts = contacts
        .where((entry) => entry.matches(_query))
        .toList();
    final matchingTopics = _query.isEmpty
        ? <_Entry>[]
        : [
            if ([
              s.offlineVenueMaps,
              s.venueName,
              s.venueAddress,
            ].join(' ').toLowerCase().contains(_query))
              _Entry(
                Icons.map_outlined,
                s.offlineVenueMaps,
                accent: true,
                onTap: () => _openMaps(context),
              ),
            for (final topic in topics.skip(2))
              if (topic.matches(_query)) _topicEntry(context, topic),
          ];
    final showAbout = contains(
      [s.guideAbout, s.developmentCredit, s.guideLicences].join(' '),
    );
    return ListView(
      key: const PageStorageKey('info'),
      children: [
        _GuideHeader(
          title: s.infoGuideTitle,
          searchHint: s.guideInfoSearchHint,
          onSearch: (value) => setState(() => _query = value),
          action: IconButton(
            tooltip: s.settings,
            onPressed: widget.onSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showGuide) ...[
                _EntryGroup(entries: [practicalGuide]),
                const SizedBox(height: 24),
              ],
              if (showTravel) ...[
                _Section(title: s.guideVenuesTravel, entries: [travel]),
                const SizedBox(height: 24),
              ],
              if (filteredContacts.isNotEmpty) ...[
                _Section(
                  title: s.guideEventContacts,
                  entries: filteredContacts,
                ),
                const SizedBox(height: 24),
              ],
              if (matchingTopics.isNotEmpty) ...[
                _Section(title: s.guideTitle, entries: matchingTopics),
                const SizedBox(height: 24),
              ],
              if (showOffline) ...[
                _EntryGroup(entries: [offline]),
                const SizedBox(height: 24),
              ],
              if (showAbout) _AboutCard(strings: s),
              if (!showAbout &&
                  !showGuide &&
                  !showTravel &&
                  !showOffline &&
                  filteredContacts.isEmpty &&
                  matchingTopics.isEmpty)
                Text(s.emptyGuide),
            ],
          ),
        ),
      ],
    );
  }
}

class PracticalGuideScreen extends StatefulWidget {
  const PracticalGuideScreen({super.key, required this.onOffline});

  final VoidCallback onOffline;

  @override
  State<PracticalGuideScreen> createState() => _PracticalGuideScreenState();
}

class _PracticalGuideScreenState extends State<PracticalGuideScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final topics = _guideTopics(s);
    final safety = topics.first;
    final maps = _Entry(
      Icons.map_outlined,
      s.offlineVenueMaps,
      hint: s.venueAddress,
      accent: true,
      onTap: () => _openMaps(context),
    );
    final dsb = _Entry(
      Icons.train_outlined,
      s.guideDsb,
      hint: 'DSB',
      external: true,
      onTap: () => _launchGuideLink(context, Uri.parse(_dsbSource)),
    );
    final entries = [
      if (maps.matches(_query)) maps,
      if (topics[1].matches(_query)) _topicEntry(context, topics[1]),
      if (dsb.matches(_query)) dsb,
      for (final topic in topics.skip(2))
        if (topic.matches(_query)) _topicEntry(context, topic),
    ];
    final showSafety = safety.matches(_query);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.guideTitle),
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              children: [
                _GuideHeader(
                  searchHint: s.guideIndexSearchHint,
                  onSearch: (value) => setState(() => _query = value),
                  action: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: widget.onOffline,
                      icon: const Icon(Icons.offline_pin_outlined),
                      label: Text(s.guideOfflineReady),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showSafety) ...[
                        _SafetyBanner(
                          entry: _topicEntry(
                            context,
                            safety,
                            subtitle: s.guideSafetyOffline,
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (entries.isNotEmpty) _EntryGroup(entries: entries),
                      if (!showSafety && entries.isEmpty) Text(s.emptyGuide),
                    ],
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
