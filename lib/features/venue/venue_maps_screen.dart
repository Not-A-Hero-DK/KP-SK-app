import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/guide_header_style.dart';
import '../../l10n/generated/app_localizations.dart';
import 'venue_map_selector.dart';

const _allowPreview = kDebugMode || bool.fromEnvironment('KP_VENUE_PREVIEW');

enum _VenueBuilding {
  mainVenue,
  hotel,
  hostel;

  String get place => switch (this) {
    mainVenue => 'Vejen Idrætscenter / SportsCenter Danmark',
    hotel => 'Sportshotel Vejen',
    hostel => 'Danhostel Vejen Sport',
  };

  String get address => switch (this) {
    mainVenue => 'Petersmindevej 1, 6600 Vejen',
    hotel => 'Jacob Gades Allé 1, 6600 Vejen',
    hostel => 'Petersmindevej 5A, 6600 Vejen',
  };

  String label(AppLocalizations strings) => switch (this) {
    mainVenue => strings.campusMainVenue,
    hotel => strings.venueHotelTab,
    hostel => strings.venueHostelTab,
  };
}

enum VenueFloor {
  ground('ground.webp'),
  basement('basement.webp'),
  hotel(null),
  hostel(null),
  hotelGround('hotel-ground.webp'),
  hotelFirst('hotel-first.webp');

  static const floorPlans = [ground, basement, hotelGround, hotelFirst];
  static const venueFloors = [ground, basement];
  static const hotelFloors = [hotelGround, hotelFirst];

  const VenueFloor(this.filename);
  final String? filename;

  String get asset => 'assets/venue/$filename';
  String get previewAsset => 'assets/venue/preview-$filename';

  String label(AppLocalizations strings) => switch (this) {
    ground || hotelGround => strings.groundFloor,
    hotelFirst => strings.venueHotelFirstFloor,
    basement => strings.basementFloor,
    hotel => strings.venueHotelTab,
    hostel => strings.venueHostelTab,
  };
}

String? _assetFor(
  Set<String> assets,
  VenueFloor floor, {
  required bool allowPreview,
}) {
  if (floor.filename == null) return null;
  if (assets.contains(floor.asset)) return floor.asset;
  if (allowPreview && assets.contains(floor.previewAsset)) {
    return floor.previewAsset;
  }
  return null;
}

Future<Set<VenueFloor>> bundledVenueFloors(
  AssetBundle bundle, {
  bool allowPreview = _allowPreview,
}) async {
  final assets = (await AssetManifest.loadFromAssetBundle(bundle))
      .listAssets()
      .toSet();
  return {
    for (final floor in VenueFloor.floorPlans)
      if (_assetFor(assets, floor, allowPreview: allowPreview) != null) floor,
  };
}

Future<Uint8List?> loadBundledFloor(
  AssetBundle bundle,
  VenueFloor floor, {
  bool allowPreview = _allowPreview,
}) async {
  final assets = (await AssetManifest.loadFromAssetBundle(bundle))
      .listAssets()
      .toSet();
  final key = _assetFor(assets, floor, allowPreview: allowPreview);
  if (key == null) return null;
  final data = await bundle.load(key);
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

class VenueMapsScreen extends StatefulWidget {
  const VenueMapsScreen({super.key, this.loadFloor, this.openLink});

  final Future<Uint8List?> Function(VenueFloor)? loadFloor;
  final Future<bool> Function(Uri)? openLink;

  @override
  State<VenueMapsScreen> createState() => _VenueMapsScreenState();
}

class _VenueMapsScreenState extends State<VenueMapsScreen> {
  _VenueBuilding _building = _VenueBuilding.mainVenue;
  VenueFloor _venueLevel = VenueFloor.ground;
  VenueFloor _hotelLevel = VenueFloor.hotelGround;

  VenueFloor get _activeFloor => switch (_building) {
    _VenueBuilding.mainVenue => _venueLevel,
    _VenueBuilding.hotel => _hotelLevel,
    _VenueBuilding.hostel => VenueFloor.hostel,
  };
  AssetBundle? _bundle;
  late Future<Uint8List?> _data;
  final _viewport = GlobalKey();
  final _transform = TransformationController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (!identical(_bundle, bundle)) {
      _bundle = bundle;
      _loadFloor();
    }
  }

  void _loadFloor() {
    final floor = _activeFloor;
    if (floor.filename == null) return;
    _data = widget.loadFloor?.call(floor) ?? loadBundledFloor(_bundle!, floor);
  }

  void _selectBuilding(_VenueBuilding building) {
    if (_building == building) return;
    setState(() {
      _building = building;
      _transform.value = Matrix4.identity();
      _loadFloor();
    });
  }

  void _selectLevel(VenueFloor floor) {
    if (_activeFloor == floor) return;
    setState(() {
      if (_building == _VenueBuilding.hotel) {
        _hotelLevel = floor;
      } else {
        _venueLevel = floor;
      }
      _transform.value = Matrix4.identity();
      _loadFloor();
    });
  }

  void _openFullscreen(Uint8List bytes, String label) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _FullscreenVenueMap(bytes: bytes, label: label),
      ),
    );
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final roles = theme.colorScheme;
    return Scaffold(
      appBar: guideAppBar(
        context,
        title: Text(strings.offlineVenueMaps),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              children: [
                VenueMapSelector(
                  options: _VenueBuilding.values,
                  selected: _building,
                  label: (building) => building.label(strings),
                  onSelected: _selectBuilding,
                ),
                if (_building != _VenueBuilding.hostel) ...[
                  const SizedBox(height: 8),
                  VenueMapSelector(
                    options: _building == _VenueBuilding.hotel
                        ? VenueFloor.hotelFloors
                        : VenueFloor.venueFloors,
                    selected: _activeFloor,
                    label: (floor) => floor.label(strings),
                    onSelected: _selectLevel,
                  ),
                  const SizedBox(height: 8),
                ],
                if (_activeFloor.filename != null) ...[
                  _VenuePlaceHeading(building: _building),
                  const SizedBox(height: 8),
                  FutureBuilder<Uint8List?>(
                    key: ValueKey(_activeFloor),
                    future: _data,
                    builder: (context, result) {
                      if (result.connectionState != ConnectionState.done) {
                        return const LinearProgressIndicator();
                      }
                      final bytes = result.data;
                      if (bytes == null) {
                        return Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              result.hasError
                                  ? strings.venueMapLoadFailed
                                  : strings.venueMapNotBundled,
                            ),
                          ),
                        );
                      }
                      final floorLabel = _activeFloor.label(strings);
                      final label = _building == _VenueBuilding.hotel
                          ? 'Sportshotel Vejen · $floorLabel'
                          : floorLabel;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Icon(
                                      Icons.offline_pin_outlined,
                                      size: 16,
                                      color: roles.primary,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '  ${strings.venueOfflineMap}',
                                  ),
                                ],
                              ),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: roles.primary,
                              ),
                            ),
                          ),
                          Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            color: roles.surfaceContainerLowest,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: roles.outlineVariant),
                            ),
                            child: MergeSemantics(
                              child: Semantics(
                                button: true,
                                hint: strings.venueFullscreen,
                                child: InkWell(
                                  onTap: () => _openFullscreen(bytes, label),
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: AspectRatio(
                                      aspectRatio: 16 / 9,
                                      child: _FloorPlanViewer(
                                        key: _viewport,
                                        controller: _transform,
                                        bytes: bytes,
                                        label: label,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _MapZoomControls(
                            controller: _transform,
                            viewport: _viewport,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            strings.venueMapZoomHint,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: roles.onSurfaceVariant,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
                const SizedBox(height: 12),
                if (_building == _VenueBuilding.hostel)
                  _AccommodationMapPanel(
                    key: const ValueKey('venue-accommodation-details'),
                    openLink: widget.openLink,
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _openVenueLink(
                          context,
                          _venueDirections(_building),
                          widget.openLink,
                        ),
                        icon: const Icon(Icons.directions_outlined),
                        label: Text(
                          _building == _VenueBuilding.hotel
                              ? strings.venueHostelWalk
                              : strings.travelDirections,
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('venue-area-action'),
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                _VenueAreaScreen(openLink: widget.openLink),
                          ),
                        ),
                        icon: const Icon(Icons.public),
                        label: Text(strings.campusOverviewTitle),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VenuePlaceHeading extends StatelessWidget {
  const _VenuePlaceHeading({required this.building});
  final _VenueBuilding building;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      key: building == _VenueBuilding.hotel
          ? const ValueKey('venue-accommodation-details')
          : null,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(building.place, style: theme.textTheme.titleMedium),
        ),
        const SizedBox(height: 2),
        Text(building.address, style: theme.textTheme.bodySmall),
        if (building == _VenueBuilding.mainVenue)
          Text(s.campusParking, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

Uri _venueDirections(_VenueBuilding building) {
  const main = _VenueBuilding.mainVenue;
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    if (building != main) ...{
      'origin': 'Vejen Idrætscenter, ${main.address}',
      'travelmode': 'walking',
    },
    'destination': building == main
        ? 'Vejen Idrætscenter, ${main.address}'
        : [building.place, building.address].join(', '),
  });
}

Future<void> _openVenueLink(
  BuildContext context,
  Uri uri,
  Future<bool> Function(Uri)? openLink,
) async {
  final s = AppLocalizations.of(context)!;
  try {
    final opened =
        await (openLink?.call(uri) ??
            launchUrl(
              uri,
              mode: LaunchMode.externalApplication,
              webOnlyWindowName: '_blank',
            ));
    if (opened) return;
  } on PlatformException {
    // An external app may not be available on this device.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(s.guideOpenLinkFailed)));
  }
}

class _AccommodationMapPanel extends StatelessWidget {
  const _AccommodationMapPanel({super.key, this.openLink});
  final Future<bool> Function(Uri)? openLink;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _VenuePlaceHeading(building: _VenueBuilding.hostel),
            const SizedBox(height: 12),
            Text(s.venueHostelRouteSummary),
            const SizedBox(height: 4),
            Text(s.venueHostelNoIndoorMap, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => _openVenueLink(
                    context,
                    _venueDirections(_VenueBuilding.hostel),
                    openLink,
                  ),
                  icon: const Icon(Icons.directions_walk),
                  label: Text(s.venueHostelWalk),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openVenueLink(
                    context,
                    Uri.https('danhostelvejen.dk', '/virtueltour/'),
                    openLink,
                  ),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(s.venueHostelTour),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VenueAreaScreen extends StatelessWidget {
  const _VenueAreaScreen({this.openLink});
  final Future<bool> Function(Uri)? openLink;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: guideAppBar(context, title: Text(s.campusOverviewTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(s.campusGoogleMapOnline),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (label, layer) in [
                      (s.campusMapLayer, 'roadmap'),
                      (s.campusSatelliteLayer, 'satellite'),
                    ])
                      OutlinedButton.icon(
                        onPressed: () => _openVenueLink(
                          context,
                          Uri.https('www.google.com', '/maps/@', {
                            'api': '1',
                            'map_action': 'map',
                            'center': '55.4748,9.1186',
                            'zoom': '16',
                            'basemap': layer,
                          }),
                          openLink,
                        ),
                        icon: const Icon(Icons.open_in_new),
                        label: Text(label),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final building in _VenueBuilding.values) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: _VenuePlaceHeading(building: building),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FullscreenVenueMap extends StatefulWidget {
  const _FullscreenVenueMap({required this.bytes, required this.label});

  final Uint8List bytes;
  final String label;

  @override
  State<_FullscreenVenueMap> createState() => _FullscreenVenueMapState();
}

class _FullscreenVenueMapState extends State<_FullscreenVenueMap> {
  final _controller = TransformationController();
  final _viewport = GlobalKey();
  int? _turns;
  Orientation? _orientation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final orientation = MediaQuery.orientationOf(context);
    if (_orientation != orientation) {
      _orientation = orientation;
      _turns = null;
      _controller.value = Matrix4.identity();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final turns = _turns ?? (_orientation == Orientation.portrait ? 1 : 0);
    return Scaffold(
      appBar: guideAppBar(
        context,
        title: Text(widget.label, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: _FloorPlanViewer(
                key: _viewport,
                controller: _controller,
                bytes: widget.bytes,
                label: widget.label,
                turns: turns,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Text(
                s.venueMapZoomHint,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            _MapZoomControls(
              controller: _controller,
              viewport: _viewport,
              onRotate: () => setState(() {
                _turns = (turns + 1) % 4;
                _controller.value = Matrix4.identity();
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloorPlanViewer extends StatelessWidget {
  const _FloorPlanViewer({
    super.key,
    required this.controller,
    required this.bytes,
    required this.label,
    this.turns = 0,
  });

  final TransformationController controller;
  final Uint8List bytes;
  final String label;
  final int turns;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: ColoredBox(
        color: Colors.white,
        child: InteractiveViewer(
          transformationController: controller,
          minScale: 1,
          maxScale: 6,
          child: RotatedBox(
            quarterTurns: turns,
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              semanticLabel: label,
              errorBuilder: (context, error, stackTrace) => Center(
                child: Text(
                  AppLocalizations.of(context)!.venueMapLoadFailed,
                  style: const TextStyle(color: Colors.black87),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MapZoomControls extends StatelessWidget {
  const _MapZoomControls({
    required this.controller,
    required this.viewport,
    this.onRotate,
  });

  final VoidCallback? onRotate;

  final TransformationController controller;
  final GlobalKey viewport;

  void _zoom(double factor) {
    final size = viewport.currentContext?.size;
    if (size == null) return;
    final current = controller.value.getMaxScaleOnAxis();
    final target = (current * factor).clamp(1.0, 6.0);
    if (target <= 1) {
      controller.value = Matrix4.identity();
      return;
    }
    final center = size.center(Offset.zero);
    final scene = controller.toScene(center);
    final x = (center.dx - scene.dx * target).clamp(
      size.width * (1 - target),
      0.0,
    );
    final y = (center.dy - scene.dy * target).clamp(
      size.height * (1 - target),
      0.0,
    );
    controller.value = Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(target, target, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        IconButton(
          tooltip: strings.zoomOutMap,
          icon: const Icon(Icons.zoom_out),
          onPressed: () => _zoom(1 / 1.5),
        ),
        IconButton(
          tooltip: strings.zoomInMap,
          icon: const Icon(Icons.zoom_in),
          onPressed: () => _zoom(1.5),
        ),
        IconButton(
          tooltip: strings.resetMapZoom,
          icon: const Icon(Icons.fit_screen),
          onPressed: () => controller.value = Matrix4.identity(),
        ),
        if (onRotate != null)
          IconButton(
            tooltip: strings.venueRotateMap,
            icon: const Icon(Icons.rotate_right),
            onPressed: onRotate,
          ),
        ValueListenableBuilder<Matrix4>(
          valueListenable: controller,
          builder: (context, matrix, _) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Text(
              NumberFormat.percentPattern(strings.localeName)
                  .format(matrix.getMaxScaleOnAxis()),
            ),
          ),
        ),
      ],
    );
  }
}

class OfflineVenueStatus extends StatefulWidget {
  const OfflineVenueStatus({super.key});

  @override
  State<OfflineVenueStatus> createState() => _OfflineVenueStatusState();
}

class _OfflineVenueStatusState extends State<OfflineVenueStatus> {
  AssetBundle? _bundle;
  Future<Set<VenueFloor>>? _floors;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (!identical(_bundle, bundle)) {
      _bundle = bundle;
      _floors = bundledVenueFloors(bundle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    return FutureBuilder<Set<VenueFloor>>(
      future: _floors,
      builder: (context, result) {
        if (result.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        return Text(
          result.data?.length == VenueFloor.floorPlans.length
              ? strings.offlineMapsIncluded
              : result.data?.isNotEmpty == true
              ? strings.offlineMapsPartial
              : strings.offlineMapsUnavailable,
        );
      },
    );
  }
}
