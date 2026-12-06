import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';

const _allowPreview = kDebugMode || bool.fromEnvironment('KP_VENUE_PREVIEW');

enum VenueFloor {
  ground('ground.webp'),
  basement('basement.webp');

  const VenueFloor(this.filename);
  final String filename;

  String get asset => 'assets/venue/$filename';
  String get previewAsset => 'assets/venue/preview-$filename';

  String label(AppLocalizations strings) => switch (this) {
    ground => strings.groundFloor,
    basement => strings.basementFloor,
  };
}

String? _assetFor(
  Set<String> assets,
  VenueFloor floor, {
  required bool allowPreview,
}) {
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
    for (final floor in VenueFloor.values)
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
  const VenueMapsScreen({super.key, this.loadFloor});

  final Future<Uint8List?> Function(VenueFloor)? loadFloor;

  @override
  State<VenueMapsScreen> createState() => _VenueMapsScreenState();
}

class _VenueMapsScreenState extends State<VenueMapsScreen> {
  VenueFloor _selected = VenueFloor.ground;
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
    final floor = _selected;
    _data = widget.loadFloor?.call(floor) ?? loadBundledFloor(_bundle!, floor);
  }

  void _selectFloor(VenueFloor floor) {
    if (_selected == floor) return;
    setState(() {
      _selected = floor;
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
      appBar: AppBar(
        backgroundColor: roles.surfaceContainerLow,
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
                Semantics(
                  header: true,
                  child: Text(
                    strings.venueName,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  strings.venueAddress,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: roles.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final floor in VenueFloor.values)
                      ChoiceChip(
                        label: Text(floor.label(strings)),
                        selected: _selected == floor,
                        onSelected: (select) {
                          if (select) _selectFloor(floor);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                FutureBuilder<Uint8List?>(
                  key: ValueKey(_selected),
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
                    final label = _selected.label(strings);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _openFullscreen(bytes, label),
                              icon: const Icon(Icons.fullscreen),
                              label: Text(strings.venueFullscreen),
                            ),
                            _MapZoomControls(
                              controller: _transform,
                              viewport: _viewport,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Card(
                          margin: EdgeInsets.zero,
                          clipBehavior: Clip.antiAlias,
                          color: roles.surfaceContainerLowest,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: roles.outlineVariant),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: _FloorPlanViewer(
                                key: _viewport,
                                controller: _transform,
                                bytes: bytes,
                                label: label,
                                onTap: () => _openFullscreen(bytes, label),
                              ),
                            ),
                          ),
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
      appBar: AppBar(
        title: Text(widget.label),
        actions: [
          IconButton(
            tooltip: s.venueRotateMap,
            onPressed: () {
              setState(() {
                _turns = (turns + 1) % 4;
                _controller.value = Matrix4.identity();
              });
            },
            icon: const Icon(Icons.rotate_right),
          ),
        ],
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
            _MapZoomControls(controller: _controller, viewport: _viewport),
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
    this.onTap,
  });

  final TransformationController controller;
  final Uint8List bytes;
  final String label;
  final int turns;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: ColoredBox(
        color: Colors.white,
        child: InteractiveViewer(
          transformationController: controller,
          minScale: 1,
          maxScale: 6,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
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
      ),
    );
  }
}

class _MapZoomControls extends StatelessWidget {
  const _MapZoomControls({required this.controller, required this.viewport});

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
          tooltip: strings.zoomInMap,
          icon: const Icon(Icons.zoom_in),
          onPressed: () => _zoom(1.5),
        ),
        IconButton(
          tooltip: strings.zoomOutMap,
          icon: const Icon(Icons.zoom_out),
          onPressed: () => _zoom(1 / 1.5),
        ),
        IconButton(
          tooltip: strings.resetMapZoom,
          icon: const Icon(Icons.fit_screen),
          onPressed: () => controller.value = Matrix4.identity(),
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
          result.data?.length == VenueFloor.values.length
              ? strings.offlineMapsIncluded
              : result.data?.isNotEmpty == true
              ? strings.offlineMapsPartial
              : strings.offlineMapsUnavailable,
        );
      },
    );
  }
}
