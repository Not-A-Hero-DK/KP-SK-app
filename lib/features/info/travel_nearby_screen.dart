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

    _TravelAction link(
      String id,
      IconData icon,
      String label,
      Uri uri, {
      bool primary = false,
    }) => _TravelAction(
      id: id,
      label: label,
      icon: icon,
      primary: primary,
      onPressed: () => _launchGuideLink(context, uri),
    );

    _TravelAction url(String id, IconData icon, String label, String uri) =>
        link(id, icon, label, Uri.parse(uri));

    _TravelAction directions(
      String name,
      String address, {
      bool primary = true,
    }) => link(
      'directions',
      Icons.directions_outlined,
      s.travelDirections,
      _directionsTo('$name, $address'),
      primary: primary,
    );

    _TravelAction phone(String dial, {String? label, bool primary = false}) =>
        link(
          'call',
          Icons.call_outlined,
          label ?? s.travelCall,
          Uri(scheme: 'tel', path: dial),
          primary: primary,
        );

    _TravelCard taxi(
      String id,
      String name,
      String number, {
      bool booksBySms = false,
    }) {
      final dial = number.replaceAll(' ', '');
      final call = phone(
        dial,
        label: booksBySms ? s.travelCallQuestions : null,
        primary: !booksBySms,
      );
      final sms = booksBySms
          ? _TravelAction(
              id: 'sms',
              icon: Icons.sms_outlined,
              label: s.travelBookSms,
              primary: true,
              onPressed: () =>
                  _composeTaxiSms(context, dial, s.travelSmsBookingTemplate),
            )
          : link(
              'sms',
              Icons.sms_outlined,
              s.travelSms,
              Uri(scheme: 'sms', path: dial),
            );
      return _TravelCard(
        id: id,
        name: name,
        number: number,
        note: booksBySms ? s.travelSmsBookingHint : null,
        footer: _TravelPayments(
          key: Key('travel-$id-payment-methods'),
          methods: [
            if (booksBySms) ...[
              (Icons.credit_card, 'Visa'),
              (Icons.credit_card, 'Mastercard'),
              (Icons.contactless_outlined, 'Apple Pay'),
              (Icons.contactless_outlined, 'Google Pay'),
            ] else ...[
              (Icons.credit_card, s.travelPaymentCard),
              (Icons.credit_card, 'Visa/Dankort'),
              (Icons.smartphone_outlined, 'MobilePay'),
            ],
            (Icons.payments_outlined, s.travelPaymentCash),
          ],
          unavailable: booksBySms ? s.travelNoMobilePay : null,
        ),
        actions: [
          if (booksBySms) ...[sms, call] else ...[call, sms],
          _TravelAction(
            id: 'copy-number',
            label: s.travelCopyNumber,
            icon: Icons.copy_outlined,
            tertiary: true,
            onPressed: () => _copyTravelText(context, number),
          ),
          if (booksBySms)
            _TravelAction(
              id: 'copy-sms-template',
              label: s.travelCopySmsTemplate,
              icon: Icons.copy_outlined,
              tertiary: true,
              onPressed: () =>
                  _copyTravelText(context, s.travelSmsBookingTemplate),
            ),
        ],
      );
    }

    _TravelCard place(
      String id,
      String name,
      String address, {
      required int walkingMetres,
      IconData? categoryIcon,
    }) => _TravelCard(
      walkingMetres: walkingMetres,
      id: id,
      name: name,
      categoryIcon: categoryIcon,
      address: address,
      actions: [directions(name, address)],
    );

    _TravelCard pizza(
      String id,
      String name,
      String address, {
      required String number,
      required String menu,
      required int walkingMetres,
    }) => _TravelCard(
      walkingMetres: walkingMetres,
      id: id,
      name: name,
      categoryIcon: Icons.local_pizza_outlined,
      address: address,
      number: number,
      actions: [
        link(
          'menu',
          Icons.restaurant_menu_outlined,
          s.travelViewMenu,
          Uri.parse(menu),
          primary: true,
        ),
        directions(name, address, primary: false),
        phone(number.replaceAll(' ', '')),
      ],
    );

    return _MoreDetail(
      title: s.travelNearby,
      children: [
        _TravelSection(
          title: s.travelGettingHere,
          icon: Icons.pin_drop_outlined,
          children: [
            _TravelCard(
              id: 'venue',
              name: 'Vejen Idrætscenter',
              address: _venueAddress,
              note: s.travelArrivalNote,
              actions: [directions('Vejen Idrætscenter', _venueAddress)],
            ),
            _TravelCard(
              id: 'train-bus',
              name: s.travelTrainAndBus,
              actions: [
                url(
                  'dsb',
                  Icons.train_outlined,
                  s.guideDsb,
                  'https://www.dsb.dk/en/',
                ),
                url(
                  'rejseplanen',
                  Icons.directions_bus_outlined,
                  'Rejseplanen',
                  'https://www.rejseplan.dk/web/?language=en_EN',
                ),
                url(
                  'practical-info',
                  Icons.open_in_new,
                  s.guideTravel,
                  _practicalSource,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        _TravelSection(
          title: s.travelTaxi,
          icon: Icons.local_taxi_outlined,
          children: [
            taxi('dantaxi', 'Dantaxi 67', '+45 28 14 98 98'),
            taxi('fonix', 'Fønix Taxi', '+45 61 48 14 14', booksBySms: true),
          ],
        ),
        const SizedBox(height: 20),
        _TravelSection(
          title: s.travelFoodGroceries,
          icon: Icons.shopping_basket_outlined,
          children: [
            pizza(
              'pizza-shot',
              'Pizza Shot',
              'Nørregade 19, 6600 Vejen',
              walkingMetres: 1600,
              number: '+45 75 36 22 22',
              menu: 'https://pizzashot.dk/menu',
            ),
            pizza(
              'viking',
              'Viking Pizza',
              'Søndergade 12, 6600 Vejen',
              walkingMetres: 1400,
              number: '+45 75 36 10 05',
              menu: 'https://www.viking-pizza.dk/menukort',
            ),
            place(
              'rema',
              'REMA 1000',
              'Askovvej 2A, 6600 Vejen',
              walkingMetres: 1400,
              categoryIcon: Icons.shopping_basket_outlined,
            ),
            place(
              'netto',
              'Netto Centerarkaden',
              'Fr. D. 7s Gade 30, 6600 Vejen',
              walkingMetres: 2400,
              categoryIcon: Icons.shopping_basket_outlined,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _TravelSection(
          title: s.travelCharging,
          icon: Icons.ev_station_outlined,
          children: [
            place(
              'ewii',
              'Vejen Idrætscenter · EWII',
              _venueAddress,
              walkingMetres: 280,
            ),
            place(
              'circle-k',
              'Circle K Vejen',
              "Frederik d. 7's gade 40, 6600 Vejen",
              walkingMetres: 2500,
            ),
            _TravelCard(
              id: 'charging-note',
              note: s.travelChargingNote,
              actions: [
                url(
                  'ewii',
                  Icons.open_in_new,
                  s.travelCheckChargers,
                  'https://www.ewii.dk/privat/opladning-af-elbil/opladning-af-elbil-paa-farten/',
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _TravelSection extends StatelessWidget {
  const _TravelSection({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.primaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Icon(icon, size: 20, color: c.onPrimaryContainer),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: c.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final child in children) ...[const SizedBox(height: 8), child],
      ],
    );
  }
}

class _TravelCard extends StatelessWidget {
  const _TravelCard({
    required this.id,
    this.name,
    this.categoryIcon,
    this.address,
    this.walkingMetres,
    this.number,
    this.note,
    this.footer,
    required this.actions,
  });

  final String id;
  final String? name;
  final IconData? categoryIcon;
  final String? address;
  final int? walkingMetres;
  final String? number;
  final String? note;
  final Widget? footer;
  final List<_TravelAction> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _AboutPanel(
      children: [
        if (name case final title?) ...[
          Semantics(
            header: true,
            child: Row(
              children: [
                if (categoryIcon case final icon?) ...[
                  ExcludeSemantics(
                    child: Icon(
                      icon,
                      key: Key('travel-$id-category'),
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (address case final street?)
          if (walkingMetres case final metres?)
            _TravelWalkDistance(id: id, address: street, metres: metres)
          else
            Text(street, style: theme.textTheme.bodyMedium),
        if (number case final digits?)
          Text(digits, style: StitchType.mono(theme.textTheme.bodyMedium)),
        if (note case final detail?) ...[
          if (address != null || number != null) const SizedBox(height: 4),
          Text(detail, style: theme.textTheme.bodyMedium),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final action in actions)
              _TravelActionButton(
                key: Key('travel-$id-${action.id}'),
                action: action,
                destination: name,
              ),
          ],
        ),
        if (footer case final details?) ...[
          const SizedBox(height: 12),
          details,
        ],
      ],
    );
  }
}

class _TravelPayments extends StatelessWidget {
  const _TravelPayments({super.key, required this.methods, this.unavailable});

  final List<(IconData, String)> methods;
  final String? unavailable;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            s.travelPaymentMethods,
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: 5),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (icon, label) in methods)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: c.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(child: Icon(icon, size: 15)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(label, style: theme.textTheme.labelMedium),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (unavailable case final method?) ...[
          const SizedBox(height: 5),
          Text(
            method,
            style: theme.textTheme.bodySmall?.copyWith(
              color: c.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// Distances are Google Maps walking routes from the address marked in
/// _venueAddress, not straight-line or driving distances. Keep them available
/// offline and refresh the source routes before a future edition.
class _TravelWalkDistance extends StatelessWidget {
  const _TravelWalkDistance({
    required this.id,
    required this.address,
    required this.metres,
  });

  final String id;
  final String address;
  final int metres;

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final format = NumberFormat.decimalPattern(
      language == 'nn' ? 'nb' : language,
    );
    final range = metres < 1000
        ? '${format.format(metres)} m'
        : '${format.format(metres / 1000)} km';
    final theme = Theme.of(context);
    final street = Text(address, style: theme.textTheme.bodyMedium);
    final distance = Text(
      '($range)',
      key: Key('travel-$id-walking-distance'),
      textAlign: TextAlign.end,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled = MediaQuery.textScalerOf(context).scale(14);
        if (constraints.maxWidth < scaled * 8) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [street, distance],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: street),
            const SizedBox(width: 8),
            distance,
          ],
        );
      },
    );
  }
}

class _TravelAction {
  const _TravelAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.tertiary = false,
  });

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;
  final bool tertiary;
}

class _TravelActionButton extends StatelessWidget {
  const _TravelActionButton({
    super.key,
    required this.action,
    this.destination,
  });

  final _TravelAction action;
  final String? destination;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final icon = Icon(action.icon, size: 18);
    final label = Text(
      action.label,
      semanticsLabel: destination == null
          ? null
          : '${action.label}: $destination',
    );
    const minimumSize = Size(48, 48);
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
    if (action.primary) {
      return FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          overlayColor: c.onPrimary,
          minimumSize: minimumSize,
          padding: padding,
        ),
        onPressed: action.onPressed,
        icon: icon,
        label: label,
      );
    }
    if (action.tertiary) {
      return TextButton.icon(
        style: TextButton.styleFrom(minimumSize: minimumSize, padding: padding),
        onPressed: action.onPressed,
        icon: icon,
        label: label,
      );
    }
    return OutlinedButton.icon(
      style:
          OutlinedButton.styleFrom(
            minimumSize: minimumSize,
            padding: padding,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(width: 3, color: c.primary)
                  : BorderSide(color: c.outline),
            ),
          ),
      onPressed: action.onPressed,
      icon: icon,
      label: label,
    );
  }
}

/// Opens only the editable system composer; it does not send anything.
Future<void> _composeTaxiSms(
  BuildContext context,
  String recipient,
  String body,
) async {
  if (!kIsWeb) {
    try {
      final shown = await const MethodChannel(
        'kp_sk/taxi_sms',
      ).invokeMethod<bool>('compose', {'recipient': recipient, 'body': body});
      if (shown == true) return;
    } on MissingPluginException {
      // Desktop builds and older runners can still try a recipient-only link.
    } on PlatformException {
      // The copy actions remain available when there is no native composer.
    }
  }
  if (!context.mounted) return;
  try {
    if (await launchUrl(
      Uri(scheme: 'sms', path: recipient),
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_self',
    )) {
      return;
    }
  } catch (_) {
    // No SMS handler. The user can copy both number and template instead.
  }
  if (context.mounted) {
    final s = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(s.guideOpenLinkFailed)));
  }
}

Future<void> _copyTravelText(BuildContext context, String text) async {
  final s = AppLocalizations.of(context)!;
  var message = s.guideCopied;
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } catch (_) {
    message = s.guideCopyFailed;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
