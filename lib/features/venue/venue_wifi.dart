import '../../l10n/generated/app_localizations.dart';

const _hotel = 'Sportshotel Vejen';
const _hostel = 'Danhostel Vejen';
const _sportsCentre = 'Vejen Idrætscenter';
const _hotelNetwork = 'Sportshotel Vejen';
const _guestNetwork = 'VIC-GUEST';

/// Bundled for offline use by both Today and the on-site FAQ. Network names
/// are case-sensitive and must not be translated.
String venueWifiDetails(AppLocalizations strings) => [
  strings.venueWifiNoPassword,
  strings.venueWifiOneLocation(_hotelNetwork, _hotel),
  strings.venueWifiTwoLocations(_guestNetwork, _hostel, _sportsCentre),
].join('\n');
