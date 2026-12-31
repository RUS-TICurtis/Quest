import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/env/env.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/world/radar/data/quest_place.dart';
import 'package:quest/features/world/radar/data/radar_location_service.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_cached_tile_provider.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_tile_config.dart';

/// Reusable app-wide interactive map pin picker for Events, Gatherings,
/// Meeting Sites, Beacons, and Chat Location Pins.
class MapLocationPickerSheet extends ConsumerStatefulWidget {
  final LatLng? initialLocation;
  final String initialLabel;
  final String title;
  final String confirmLabel;

  const MapLocationPickerSheet({
    super.key,
    this.initialLocation,
    this.initialLabel = '',
    this.title = 'Pick Location',
    this.confirmLabel = 'Use This Location',
  });

  static Future<PickedMapLocation?> show(
    BuildContext context, {
    LatLng? initialLocation,
    String initialLabel = '',
    String title = 'Pick Location',
    String confirmLabel = 'Use This Location',
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<PickedMapLocation>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MapLocationPickerSheet(
        initialLocation: initialLocation,
        initialLabel: initialLabel,
        title: title,
        confirmLabel: confirmLabel,
      ),
    );
  }

  @override
  ConsumerState<MapLocationPickerSheet> createState() =>
      _MapLocationPickerSheetState();
}

class _MapLocationPickerSheetState
    extends ConsumerState<MapLocationPickerSheet> {
  final MapController _mapController = MapController();
  final RadarCachedTileProvider _tileProvider = RadarCachedTileProvider();
  final RadarTileFallbackController _tileFallback =
      RadarTileFallbackController();
  late final TextEditingController _labelController;

  late LatLng _selectedPoint;
  String? _selectedHubId;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _selectedPoint =
        widget.initialLocation ?? const LatLng(5.6037, -0.1870);
    _labelController = TextEditingController(text: widget.initialLabel);
    if (widget.initialLocation == null) {
      Future.microtask(() => _locateMe(requestPermission: false));
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    _tileFallback.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _locateMe({bool requestPermission = true}) async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final pos = await ref
          .read(radarLocationServiceProvider)
          .getCurrentForegroundPosition(
            requestPermissionIfNeeded: requestPermission,
          );
      if (pos != null && mounted) {
        final target = LatLng(pos.latitude, pos.longitude);
        setState(() {
          _selectedPoint = target;
          _selectedHubId = null;
        });
        _mapController.move(target, 15.0);
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final hubs = ref.watch(radarProvider).value?.hubs ?? const <HubLocation>[];
    final tileUserAgent =
        Env.isDev ? 'com.quest.quest.dev' : 'com.quest.quest';

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border(top: BorderSide(color: colors.border)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(LucideIcons.x, size: 19, color: colors.textMuted),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Interactive Map with centered pin crosshair
              SizedBox(
                height: 240,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: _selectedPoint,
                          initialZoom: 14.5,
                          minZoom: 3,
                          maxZoom: 18,
                          onPositionChanged: (camera, hasGesture) {
                            if (hasGesture) {
                              setState(() {
                                _selectedPoint = camera.center;
                                _selectedHubId = null;
                              });
                            }
                          },
                        ),
                        children: [
                          ListenableBuilder(
                            listenable: _tileFallback,
                            builder: (context, _) {
                              final source = _tileFallback.activeSource;
                              return TileLayer(
                                key: ValueKey('picker_tile_${source.name}'),
                                urlTemplate: source.urlTemplate,
                                tileProvider: _tileProvider,
                                userAgentPackageName: tileUserAgent,
                                tileBuilder: source.applyDarkMatrix
                                    ? questRadarDarkTileBuilder
                                    : null,
                                errorTileCallback: (_, _, _) =>
                                    _tileFallback.recordTileError(),
                              );
                            },
                          ),
                        ],
                      ),
                      // Centered crosshair pin
                      IgnorePointer(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 24),
                            child: Icon(
                              LucideIcons.mapPin,
                              size: 34,
                              color: colors.questBlue,
                            ),
                          ),
                        ),
                      ),
                      // Locate Me button
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: FloatingActionButton.small(
                          heroTag: 'picker_locate',
                          backgroundColor: colors.surface,
                          foregroundColor: colors.questBlue,
                          onPressed: _locating ? null : _locateMe,
                          child: _locating
                              ? SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colors.questBlue,
                                  ),
                                )
                              : const Icon(LucideIcons.locateFixed, size: 18),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Quick-pick verified meeting sites
              if (hubs.isNotEmpty) ...[
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: hubs.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final hub = hubs[idx];
                      final selected = _selectedHubId == hub.id;
                      return ChoiceChip(
                        label: Text(
                          hub.name,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        visualDensity: VisualDensity.compact,
                        selected: selected,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _selectedHubId = hub.id;
                            _labelController.text = hub.name;
                            if (hub.lat != null && hub.lng != null) {
                              _selectedPoint = LatLng(hub.lat!, hub.lng!);
                              _mapController.move(_selectedPoint, 15.5);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],

              TextField(
                controller: _labelController,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: colors.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Place name or landmark (optional)',
                  hintStyle: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  filled: true,
                  fillColor: colors.background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: colors.border),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.questBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(LucideIcons.check, size: 17),
                  label: Text(
                    widget.confirmLabel,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    final label = _labelController.text.trim().isNotEmpty
                        ? _labelController.text.trim()
                        : '${_selectedPoint.latitude.toStringAsFixed(4)}, ${_selectedPoint.longitude.toStringAsFixed(4)}';
                    Navigator.pop(
                      context,
                      PickedMapLocation(
                        lat: _selectedPoint.latitude,
                        lng: _selectedPoint.longitude,
                        label: label,
                        hubId: _selectedHubId,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
