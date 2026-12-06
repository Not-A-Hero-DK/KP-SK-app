import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../book/book_screen.dart';
import '../programme/programme.dart';
import '../venue/venue_maps_screen.dart';

part 'offline_status_screen.dart';
part 'guide_components.dart';
part 'guide_topics.dart';
part 'travel_nearby_screen.dart';
part 'event_information.dart';
part 'event_information_content.dart';

const _practicalSource = 'https://knudepunkt27.dk/practical-info/';
const _safetySource = 'https://knudepunkt27.dk/safety-and-policies/';
const _faqSource = 'https://knudepunkt27.dk/faqs/';
const _organisersSource = 'https://knudepunkt27.dk/about-knudepunkt-2027/';
const _contactsSource = 'https://knudepunkt27.dk/contact/';
const _programmeEmail = 'content@knudepunkt27.dk';
const _organiserEmail = 'info@knudepunkt27.dk';
const _safetyEmail = 'safe@knudepunkt27.dk';
const _developerEmail = 'app@notahero.dk';
const _feedbackSubject = 'Feedback to Knud.app';

Future<String?> _loadInstalledAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final version = info.version.trim();
    final buildNumber = info.buildNumber.trim();
    if (version.isEmpty) return null;
    return buildNumber.isEmpty || version.contains('+')
        ? version
        : '$version+$buildNumber';
  } catch (_) {
    // Metadata may be unavailable in an embedded or development build.
    return null;
  }
}

Uri _developerMail({bool feedback = false}) => Uri(
  scheme: 'mailto',
  path: _developerEmail,
  // Mail clients expect %20, not the plus signs generated for HTTP forms.
  query: feedback ? 'subject=${Uri.encodeComponent(_feedbackSubject)}' : null,
);

class InformationScreen extends StatelessWidget {
  const InformationScreen({
    super.key,
    required this.onSettings,
    required this.onOffline,
    this.onShareContact,
    this.onSavedContacts,
  });

  final VoidCallback onSettings;
  final VoidCallback onOffline;
  final VoidCallback? onShareContact;
  final VoidCallback? onSavedContacts;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final topics = _guideTopics(s);
    return ListView(
      key: const PageStorageKey('info'),
      children: [
        _GuideHeader(title: s.info),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SafetyBanner(
                title: s.guideSafetyOnSite,
                entries: [
                  _topicEntry(
                    context,
                    _Topic(
                      s.guideSafetyHosts,
                      Icons.health_and_safety_outlined,
                      s.guideSafetyHostsDetails,
                      _safetySource,
                      email: _safetyEmail,
                    ),
                  ),
                  _topicEntry(
                    context,
                    _Topic(
                      s.guideQuietSpaces,
                      Icons.volume_off_outlined,
                      s.guideQuietSpacesDetails,
                      null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _EntryGroup(
                entries: [
                  _Entry(
                    Icons.map_outlined,
                    s.offlineVenueMaps,
                    accent: true,
                    onTap: () => _openMaps(context),
                  ),
                  _Entry(
                    Icons.directions_outlined,
                    s.travelNearby,
                    onTap: () => _open(context, const _TravelNearbyScreen()),
                  ),
                  _topicEntry(context, topics[1]),
                  _topicEntry(context, topics[0]),
                  _Entry(
                    Icons.offline_pin_outlined,
                    s.offlineGuideTitle,
                    onTap: onOffline,
                  ),
                ],
              ),
              if (onShareContact != null || onSavedContacts != null) ...[
                const SizedBox(height: 20),
                _Section(
                  title: s.guideSocialTools,
                  entries: [
                    if (onShareContact case final open?)
                      _Entry(
                        Icons.contact_page_outlined,
                        s.shareMyContact,
                        onTap: open,
                      ),
                    if (onSavedContacts case final open?)
                      _Entry(
                        Icons.contacts_outlined,
                        s.savedContacts,
                        onTap: open,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              _Section(
                title: s.guideEventContacts,
                entries: [
                  _Entry(
                    Icons.groups_outlined,
                    s.guideOrganisers,
                    onTap: () => _open(context, const _OrganisersScreen()),
                  ),
                  _Entry(
                    Icons.support_agent,
                    s.guideInformationDeskFaq,
                    onTap: () => _open(context, const _DeskScreen()),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _EntryGroup(
                entries: [
                  _Entry(
                    Icons.notifications_none,
                    s.guideEventUpdates,
                    onTap: () => openEventUpdates(context),
                  ),
                  _Entry(
                    Icons.settings_outlined,
                    s.settings,
                    onTap: onSettings,
                    key: const Key('info-settings'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
