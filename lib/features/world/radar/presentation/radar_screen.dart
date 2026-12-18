import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/world/radar/data/beacon_model.dart';
import 'package:quest/features/world/radar/data/radar_location_service.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';
import 'package:quest/features/world/radar/data/radar_repository.dart';
import 'package:quest/features/world/radar/presentation/widgets/drop_beacon_sheet.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_avatar_marker.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_bottom_sheet.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_privacy_sheet.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_tile_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RadarScreen extends ConsumerStatefulWidget {
  const RadarScreen({super.key});

  @override
  ConsumerState<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends ConsumerState<RadarScreen> {
  final MapController _mapController = MapController();
  final RadarTileFallbackController _tileFallback =
      RadarTileFallbackController();
  Timer? _viewportDebounce;

  LatLng _myPosition = const LatLng(5.6037, -0.1870); // Default Accra fallback
  bool _hasGpsFix = false;
  List<RadarMapUser> _viewportUsers = const [];

  late RadarVisibilityMode _visibilityMode;
  DateTime? _ghostUntil;
  late bool _isFuzzy;
  late String _statusEmoji;
  late String _statusText;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(localStorageServiceProvider);
    _visibilityMode = RadarVisibilityMode.fromDb(prefs.radarVisibilityMode);
    final ghostMs = prefs.radarGhostUntilMs;
    _ghostUntil = ghostMs != null
        ? DateTime.fromMillisecondsSinceEpoch(ghostMs)
        : null;
    if (_ghostUntil != null && DateTime.now().isAfter(_ghostUntil!)) {
      _visibilityMode = RadarVisibilityMode.guilds;
      _ghostUntil = null;
    }
    _isFuzzy = prefs.radarFuzzyLocation;
    _statusEmoji = prefs.radarStatusEmoji;
    _statusText = prefs.radarStatusText;

    Future.microtask(_initLocationAndViewport);
  }

  @override
  void dispose() {
    _viewportDebounce?.cancel();
    _tileFallback.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _initLocationAndViewport() async {
    final pos = await ref
        .read(radarLocationServiceProvider)
        .getCurrentForegroundPosition();
    if (pos != null && mounted) {
      final fuzzed = RadarLocationService.fuzzCoordinates(
        pos.latitude,
        pos.longitude,
        isFuzzy: _isFuzzy,
      );
      setState(() {
        _myPosition = fuzzed;
        _hasGpsFix = true;
      });
      _mapController.move(fuzzed, 14.2);

      await ref.read(radarRepositoryProvider).upsertUserLocation(
            lat: fuzzed.latitude,
            lng: fuzzed.longitude,
            accuracyMeters: pos.accuracy,
            heading: pos.heading,
            speedMps: pos.speed,
            visibilityMode: _visibilityMode,
            ghostUntil: _ghostUntil,
            isFuzzy: _isFuzzy,
            statusEmoji: _statusEmoji,
            statusText: _statusText,
          );
    }
    _fetchCurrentViewport();
  }

  void _onMapPositionChanged(MapCamera camera, bool hasGesture) {
    _viewportDebounce?.cancel();
    _viewportDebounce = Timer(const Duration(milliseconds: 350), () {
      _fetchViewportForBounds(camera.visibleBounds);
    });
  }

  Future<void> _fetchCurrentViewport() async {
    try {
      final bounds = _mapController.camera.visibleBounds;
      await _fetchViewportForBounds(bounds);
    } catch (_) {}
  }

  Future<void> _fetchViewportForBounds(LatLngBounds bounds) async {
    final users = await ref.read(radarRepositoryProvider).fetchViewportUsers(
          swLat: bounds.southWest.latitude,
          swLng: bounds.southWest.longitude,
          neLat: bounds.northEast.latitude,
          neLng: bounds.northEast.longitude,
        );
    if (mounted) {
      setState(() => _viewportUsers = users);
    }
  }

  Future<void> _savePrivacy({
    required RadarVisibilityMode mode,
    DateTime? ghostUntil,
    required bool isFuzzy,
    required String statusEmoji,
    required String statusText,
  }) async {
    final prefs = ref.read(localStorageServiceProvider);
    await prefs.setRadarVisibilityMode(mode.dbValue);
    await prefs.setRadarGhostUntilMs(ghostUntil?.millisecondsSinceEpoch);
    await prefs.setRadarFuzzyLocation(isFuzzy);
    await prefs.setRadarStatusEmoji(statusEmoji);
    await prefs.setRadarStatusText(statusText);

    setState(() {
      _visibilityMode = mode;
      _ghostUntil = ghostUntil;
      _isFuzzy = isFuzzy;
      _statusEmoji = statusEmoji;
      _statusText = statusText;
    });

    await _initLocationAndViewport();
  }

  void _openDropBeaconSheet(HubLocation? currentHub, bool isMember) {
    DropBeaconSheet.show(
      context: context,
      notifier: ref.read(radarProvider.notifier),
      currentHub: currentHub,
      isMember: isMember,
      onPromptSignIn: () => context.push('/login'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radarState = ref.watch(radarProvider).value;
    final radarNotifier = ref.read(radarProvider.notifier);
    final currentUser = ref.watch(userProvider).value;
    final currentHub = radarState?.currentSelectedHub;
    final isCheckedIn =
        currentHub != null && (radarState?.isUserCheckedIn(currentHub.id) ?? false);
    final beacons = radarState?.activeBeacons ?? const <BeaconModel>[];

    final markers = <Marker>[
      // Self marker
      Marker(
        point: _myPosition,
        width: 56,
        height: 62,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.background,
                border: Border.all(
                  color: _visibilityMode == RadarVisibilityMode.ghost
                      ? colors.textMuted
                      : colors.questBlue,
                  width: 2.5,
                ),
              ),
              child: AppAvatar(
                name: currentUser?.name ?? 'You',
                avatarUrl: currentUser?.avatarUrl,
                radius: 17,
              ),
            ),
          ],
        ),
      ),
      // Nearby explorers
      for (final u in _viewportUsers)
        Marker(
          point: u.position,
          width: 64,
          height: 76,
          child: RadarAvatarMarker(
            user: u,
            onTap: () {
              HapticFeedback.lightImpact();
              if (u.userId.isNotEmpty) {
                context.push('/profile/${u.userId}');
              }
            },
          ),
        ),
    ];

    return Scaffold(
      backgroundColor: colors.background,
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _myPosition,
              initialZoom: 13.5,
              minZoom: 3,
              maxZoom: 18,
              onPositionChanged: _onMapPositionChanged,
            ),
            children: [
              ListenableBuilder(
                listenable: _tileFallback,
                builder: (context, _) {
                  final source = _tileFallback.activeSource;
                  return Stack(
                    children: [
                      TileLayer(
                        key: ValueKey('radar_tile_${source.name}'),
                        urlTemplate: source.urlTemplate,
                        userAgentPackageName: 'com.quest.quest',
                        tileBuilder: source.applyDarkMatrix
                            ? questRadarDarkTileBuilder
                            : null,
                        errorTileCallback: (tile, error, stackTrace) {
                          _tileFallback.recordTileError();
                        },
                      ),
                      if (source.labelOverlayUrl != null)
                        TileLayer(
                          key: ValueKey('radar_labels_${source.name}'),
                          urlTemplate: source.labelOverlayUrl!,
                          userAgentPackageName: 'com.quest.quest',
                        ),
                    ],
                  );
                },
              ),
              MarkerClusterLayerWidget(
                options: MarkerClusterLayerOptions(
                  maxClusterRadius: 48,
                  size: const Size(44, 44),
                  markers: markers,
                  builder: (context, cluster) {
                    return Container(
                      decoration: BoxDecoration(
                        color: colors.questBlue,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(blurRadius: 8, color: Colors.black54),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '+${cluster.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          // Floating Top Bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Row(
                children: [
                  _FloatingPillButton(
                    icon: LucideIcons.arrowLeft,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/connect');
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => RadarPrivacySheet.show(
                        context,
                        initialMode: _visibilityMode,
                        initialGhostUntil: _ghostUntil,
                        initialFuzzy: _isFuzzy,
                        initialEmoji: _statusEmoji,
                        initialStatusText: _statusText,
                        onSave: _savePrivacy,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: colors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _visibilityMode == RadarVisibilityMode.ghost
                                  ? LucideIcons.ghost
                                  : LucideIcons.radio,
                              size: 15,
                              color: _visibilityMode == RadarVisibilityMode.ghost
                                  ? colors.textMuted
                                  : colors.emerald,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                _visibilityMode.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Icon(
                              LucideIcons.chevronDown,
                              size: 15,
                              color: colors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _FloatingPillButton(
                    icon: LucideIcons.locateFixed,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      if (_hasGpsFix) {
                        _mapController.move(_myPosition, 14.5);
                      } else {
                        _initLocationAndViewport();
                      }
                    },
                  ),
                ],
              ),
            ),
          ),

          // Compact dynamic map attribution pill (OSM / Esri ToS)
          Positioned(
            right: 12,
            top: MediaQuery.paddingOf(context).top + 62,
            child: IgnorePointer(
              child: ListenableBuilder(
                listenable: _tileFallback,
                builder: (context, _) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.48),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _tileFallback.activeSource.attribution,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 9.5,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Draggable Bottom Sheet
          RadarBottomSheet(
            currentHub: currentHub,
            isCheckedIn: isCheckedIn,
            currentUserId:
                Supabase.instance.client.auth.currentUser?.id ?? 'u_me',
            isMember: ref.watch(authProvider).accessLevel == AccessLevel.member,
            nearbyUsers: _viewportUsers,
            beacons: beacons,
            onCheckInToggle: () {
              if (currentHub != null) {
                radarNotifier.checkInToHub(currentHub.id);
              }
            },
            onDropBeacon: () {
              _openDropBeaconSheet(
                currentHub,
                ref.read(authProvider).accessLevel == AccessLevel.member,
              );
            },
            onFlyToUser: (u) {
              _mapController.move(u.position, 15.5);
            },
            onJoinBeacon: (b) => radarNotifier.joinBeacon(b.id),
            onPromptSignIn: () => context.push('/login'),
          ),
        ],
      ),
    );
  }
}

class _FloatingPillButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _FloatingPillButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.92),
          shape: BoxShape.circle,
          border: Border.all(color: colors.border),
        ),
        child: Icon(icon, color: colors.textPrimary, size: 19),
      ),
    );
  }
}
