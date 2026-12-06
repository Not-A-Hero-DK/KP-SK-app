part of 'information_screen.dart';

// Names and addresses are bundled so they remain readable without data.
// Sources: the organiser's practical guide, Vejen Idrætscenter, DSB,
// dantaxi67.dk/kontakt, fonixtaxi.dk, pizzashot.dk/contact, viking-pizza.dk,
// REMA 1000 store 772, Netto Centerarkaden, EWII/venue, and Circle K Vejen.
const _venueAddress = 'Petersmindevej 1, 6600 Vejen';

Uri _directionsTo(String destination) => Uri.https(
  'www.google.com',
  '/maps/dir/',
  {'api': '1', 'destination': destination},
);

class _TravelNearbyScreen extends StatelessWidget {
  const _TravelNearbyScreen();

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    _Entry link(IconData icon, String label, String url) => _Entry(
      icon,
      label,
      external: true,
      onTap: () => _launchGuideLink(context, Uri.parse(url)),
    );
    _Entry place(
      IconData icon,
      String name,
      String address, {
      String? phone,
      String? dial,
    }) => _Entry(
      icon,
      name,
      subtitle: address,
      external: true,
      onTap: () => _launchGuideLink(context, _directionsTo('$name, $address')),
      trailing: phone == null || dial == null
          ? null
          : TextButton.icon(
              onPressed: () =>
                  _launchGuideLink(context, Uri(scheme: 'tel', path: dial)),
              icon: const Icon(Icons.call_outlined, size: 18),
              label: Text(phone),
            ),
    );
    return _MoreDetail(
      title: s.travelNearby,
      children: [
        _AboutPanel(
          children: [
            Text('Vejen Idrætscenter', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(s.travelArrivalNote),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _launchGuideLink(
                context,
                _directionsTo('Vejen Idrætscenter, $_venueAddress'),
              ),
              icon: const Icon(Icons.directions_outlined),
              label: Text(_venueAddress),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _Section(
          title: s.travelTrainAndBus,
          entries: [
            link(Icons.train_outlined, s.guideDsb, 'https://www.dsb.dk/en/'),
            link(
              Icons.directions_bus_outlined,
              'Rejseplanen',
              'https://www.rejseplan.dk/web/?language=en_EN',
            ),
            link(Icons.language, s.guideTravel, _practicalSource),
          ],
        ),
        const SizedBox(height: 18),
        _Section(
          title: s.travelTaxi,
          entries: [
            link(
              Icons.call_outlined,
              'Dantaxi 67 · +45 28 14 98 98',
              'tel:+4528149898',
            ),
            link(
              Icons.sms_outlined,
              'Fønix Taxa · SMS +45 61 48 14 14',
              'sms:+4561481414',
            ),
          ],
        ),
        const SizedBox(height: 18),
        _Section(
          title: s.travelFoodGroceries,
          entries: [
            place(
              Icons.local_pizza_outlined,
              'Pizza Shot',
              'Nørregade 19, 6600 Vejen',
              phone: '+45 75 36 22 22',
              dial: '+4575362222',
            ),
            place(
              Icons.local_pizza_outlined,
              'Viking Pizza',
              'Søndergade 12, 6600 Vejen',
              phone: '+45 75 36 10 05',
              dial: '+4575361005',
            ),
            place(
              Icons.shopping_basket_outlined,
              'REMA 1000',
              'Askovvej 2A, 6600 Vejen',
            ),
            place(
              Icons.shopping_basket_outlined,
              'Netto Centerarkaden',
              'Fr. D. 7s Gade 30, 6600 Vejen',
            ),
          ],
        ),
        const SizedBox(height: 18),
        _Section(
          title: s.travelCharging,
          entries: [
            place(
              Icons.ev_station_outlined,
              'Vejen Idrætscenter · EWII',
              _venueAddress,
            ),
            place(
              Icons.ev_station_outlined,
              'Circle K Vejen',
              'Frederik d. 7’s gade 40, 6600 Vejen',
            ),
            link(
              Icons.open_in_new,
              s.travelCheckChargers,
              'https://www.ewii.dk/privat/opladning-af-elbil/opladning-af-elbil-paa-farten/',
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(s.travelChargingNote, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
