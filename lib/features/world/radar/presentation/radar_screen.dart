import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/env/env.dart';
import 'package:quest/core/services/desktop_permission_helper.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/story_viewer_modal_v2.dart';
import 'package:quest/features/society/events/data/events_provider.dart';
import 'package:quest/features/world/radar/data/beacon_model.dart';
import 'package:quest/features/world/radar/data/quest_place.dart';
import 'package:quest/features/world/radar/data/radar_location_service.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';
import 'package:quest/features/world/radar/data/radar_repository.dart';
import 'package:quest/features/world/radar/presentation/widgets/drop_beacon_sheet.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_bottom_sheet.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_cached_tile_provider.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_floating_pill_button.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_friend_huddle_cluster.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_heatmap_layer.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_layer_filter_bar.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_map_markers_builder.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_place_preview_sheet.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_privacy_sheet.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_tile_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RadarScreen extends ConsumerStatefulWidget {
  final VoidCallback? onBack;

  const RadarScreen({super.key, this.onBack});

  @override
  ConsumerState<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends ConsumerState<RadarScreen> {
  final MapController _mapController = MapController();
  final RadarTileFallbackController _tileFallback =
      RadarTileFallbackController();
  final RadarCachedTileProvider _cachedTileProvider = RadarCachedTileProvider();
  Timer? _viewportDebounce;
  Timer? _beaconSweepTimer;
  StreamSubscription<Position>? _positionSub;

  LatLng _myPosition = const LatLng(5.6037, -0.1870); // Default Accra fallback
  bool _hasGpsFix = false;
  bool _showHeatmap = true;
  RadarMapLayerFilter _layerFilter = RadarMapLayerFilter.all;
  List<RadarMapUser> _viewportUsers = const [];

  late RadarVisibilityMode _visibilityMode;
  DateTime? _ghostUntil;
  late bool _isFuzzy;
  late int _proximityKm;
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
    _proximityKm = prefs.radarProximityKm;
    _statusEmoji = prefs.radarStatusEmoji;
    _statusText = prefs.radarStatusText;

    _beaconSweepTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!mounted) return;
      ref.read(radarProvider.notifier).pruneExpiredBeacons();
      setState(() {});
    });

    Future.microtask(_initLocationAndViewport);
  }

  @override
  void dispose() {
    _viewportDebounce?.cancel();
    _beaconSweepTimer?.cancel();
    _positionSub?.cancel();
    _tileFallback.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _startLivePositionStream() {
    if (_positionSub != null) return;
    _positionSub = ref
        .read(radarLocationServiceProvider)
        .watchForegroundPosition(distanceFilterMeters: 35)
        .listen((pos) {
      if (!mounted) return;
      final fuzzed = RadarLocationService.fuzzCoordinates(
        pos.latitude,
        pos.longitude,
        isFuzzy: _isFuzzy,
        jitterSeed: Supabase.instance.client.auth.currentUser?.id,
      );
      setState(() {
        _myPosition = fuzzed;
        _hasGpsFix = true;
      });
      unawaited(
        ref.read(radarRepositoryProvider).upsertUserLocation(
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
            ),
      );
    }, onError: (_) {});
  }

  Future<void> _initLocationAndViewport({
    bool showUnavailablePrompt = false,
  }) async {
    final pos = await ref
        .read(radarLocationServiceProvider)
        .getCurrentForegroundPosition();
    if (pos != null && mounted) {
      final fuzzed = RadarLocationService.fuzzCoordinates(
        pos.latitude,
        pos.longitude,
        isFuzzy: _isFuzzy,
        jitterSeed: Supabase.instance.client.auth.currentUser?.id,
      );
      setState(() {
        _myPosition = fuzzed;
        _hasGpsFix = true;
      });
      _mapController.move(fuzzed, 14.2);
      _startLivePositionStream();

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
    } else if (mounted && showUnavailablePrompt) {
      if (DesktopPermissionHelper.isDesktop) {
        await DesktopPermissionHelper.showPermissionDialog(
          context,
          type: DesktopPermissionType.location,
          title: 'Enable Location',
          message:
              'Turn on system Location Services to center Radar on your area.',
        );
      } else {
        final locService = ref.read(radarLocationServiceProvider);
        final deniedForever = await locService.isLocationPermanentlyDenied();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              deniedForever
                  ? 'Location access is off in Settings.'
                  : 'Enable location services to locate yourself.',
            ),
            action: deniedForever
                ? SnackBarAction(
                    label: 'Settings',
                    onPressed: locService.openLocationSettings,
                  )
                : null,
          ),
        );
      }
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
    required int proximityKm,
    required String statusEmoji,
    required String statusText,
  }) async {
    final prefs = ref.read(localStorageServiceProvider);
    await prefs.setRadarVisibilityMode(mode.dbValue);
    await prefs.setRadarGhostUntilMs(ghostUntil?.millisecondsSinceEpoch);
    await prefs.setRadarFuzzyLocation(isFuzzy);
    await prefs.setRadarProximityKm(proximityKm);
    await prefs.setRadarStatusEmoji(statusEmoji);
    await prefs.setRadarStatusText(statusText);

    setState(() {
      _visibilityMode = mode;
      _ghostUntil = ghostUntil;
      _isFuzzy = isFuzzy;
      _proximityKm = proximityKm;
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
      currentLocation: _hasGpsFix ? _myPosition : null,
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
    final beacons = (radarState?.activeBeacons ?? const <BeaconModel>[])
        .where((b) => !b.isExpired)
        .toList();
    final eventsWithCoords =
        (ref.watch(eventsProvider).value?.events ?? const <Event>[])
            .where((e) => e.hasCoordinates)
            .toList();
    final hubsWithCoords = (radarState?.hubs ?? const <HubLocation>[])
        .where((h) => h.hasCoordinates)
        .toList();

    final focusTarget = ref.watch(radarFocusProvider);
    if (focusTarget != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(radarFocusProvider.notifier).clear();
        _mapController.move(focusTarget.point, 15.5);
        RadarPlacePreviewSheet.show(
          context,
          place: focusTarget,
          myPosition: _hasGpsFix ? _myPosition : null,
          primaryActionLabel: focusTarget.type == QuestPlaceType.event &&
                  focusTarget.entityId != null
              ? 'Open Event'
              : null,
          onPrimaryAction: focusTarget.type == QuestPlaceType.event &&
                  focusTarget.entityId != null
              ? () => context.push('/events/${focusTarget.entityId}')
              : null,
        );
      });
    }

    final filteredUsers = (_hasGpsFix && _proximityKm > 0)
        ? (_viewportUsers
            .where(
              (u) =>
                  RadarLocationService.distanceMeters(_myPosition, u.position) <=
                  _proximityKm * 1000.0,
            )
            .toList()
          ..sort(
            (a, b) => RadarLocationService.distanceMeters(
              _myPosition,
              a.position,
            ).compareTo(
              RadarLocationService.distanceMeters(_myPosition, b.position),
            ),
          ))
        : _viewportUsers;

    final selfUser = RadarMapUser(
      userId: Supabase.instance.client.auth.currentUser?.id ?? 'u_me',
      name: currentUser?.name ?? 'You',
      avatarUrl: currentUser?.avatarUrl,
      position: _myPosition,
      updatedAt: DateTime.now(),
      statusEmoji: _statusEmoji.isNotEmpty ? _statusEmoji : null,
      statusText: _statusText.isNotEmpty ? _statusText : null,
    );

    final heatPoints = <RadarHeatPoint>[
      if (filteredUsers.isNotEmpty)
        for (final u in filteredUsers.take(12))
          RadarHeatPoint(point: u.position, intensity: u.isLiveNow ? 0.85 : 0.55),
      if (_hasGpsFix && beacons.isNotEmpty)
        RadarHeatPoint(point: _myPosition, intensity: 0.75, label: currentHub?.name),
    ];

    final markers = buildRadarMapMarkers(
      context: context,
      mapController: _mapController,
      layerFilter: _layerFilter,
      hasGpsFix: _hasGpsFix,
      myPosition: _myPosition,
      selfUser: selfUser,
      visibilityMode: _visibilityMode,
      onTapSelf: () => RadarPrivacySheet.show(
        context,
        initialMode: _visibilityMode,
        initialGhostUntil: _ghostUntil,
        initialFuzzy: _isFuzzy,
        initialProximityKm: _proximityKm,
        initialEmoji: _statusEmoji,
        initialStatusText: _statusText,
        onSave: _savePrivacy,
      ),
      filteredUsers: filteredUsers,
      eventsWithCoords: eventsWithCoords,
      hubsWithCoords: hubsWithCoords,
      beacons: beacons,
      radarNotifier: radarNotifier,
    );

    final tileUserAgent =
        Env.isDev ? 'com.quest.quest.dev' : 'com.quest.quest';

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
                        tileProvider: _cachedTileProvider,
                        userAgentPackageName: tileUserAgent,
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
                          tileProvider: _cachedTileProvider,
                          userAgentPackageName: tileUserAgent,
                        ),
                    ],
                  );
                },
              ),
              if (_hasGpsFix && _proximityKm > 0)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: _myPosition,
                      radius: _proximityKm * 1000.0,
                      useRadiusInMeter: true,
                      color: colors.questBlue.withValues(alpha: 0.06),
                      borderColor: colors.questBlue.withValues(alpha: 0.32),
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
              if (_showHeatmap)
                RadarHeatmapLayer(
                  points: heatPoints,
                  onTapHotspot: (_) {
                    final stories =
                        ref.read(storiesProvider).value ?? const <StoryItem>[];
                    if (stories.isNotEmpty) {
                      HapticFeedback.lightImpact();
                      StoryViewerModalV2.show(
                        context,
                        customStories: stories,
                        initialIndex: 0,
                      );
                    }
                  },
                ),
              MarkerClusterLayerWidget(
                options: MarkerClusterLayerOptions(
                  maxClusterRadius: 52,
                  size: const Size(74, 54),
                  markers: markers,
                  builder: (context, cluster) {
                    final clusterPoints = cluster.map((m) => m.point).toSet();
                    final matched = filteredUsers
                        .where((u) => clusterPoints.contains(u.position))
                        .take(3)
                        .toList();
                    return RadarFriendHuddleCluster(
                      totalCount: cluster.length,
                      previewUsers: matched.isNotEmpty
                          ? matched
                          : filteredUsers.take(3).toList(),
                    );
                  },
                ),
              ),
            ],
          ),

          // Floating Top Bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Row(
                  children: [
                    if (widget.onBack != null ||
                        Navigator.of(context).canPop() ||
                        context.canPop()) ...[
                      RadarFloatingPillButton(
                        icon: LucideIcons.arrowLeft,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          if (widget.onBack != null) {
                            widget.onBack!();
                          } else if (Navigator.of(context).canPop()) {
                            Navigator.of(context).pop();
                          } else if (context.canPop()) {
                            context.pop();
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                  Expanded(
                    child: GestureDetector(
                      onTap: () => RadarPrivacySheet.show(
                        context,
                        initialMode: _visibilityMode,
                        initialGhostUntil: _ghostUntil,
                        initialFuzzy: _isFuzzy,
                        initialProximityKm: _proximityKm,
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
                  RadarFloatingPillButton(
                    icon: LucideIcons.flame,
                    isActive: _showHeatmap,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showHeatmap = !_showHeatmap);
                    },
                  ),
                  const SizedBox(width: 8),
                  RadarFloatingPillButton(
                    icon: LucideIcons.locateFixed,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      if (_hasGpsFix) {
                        _mapController.move(_myPosition, 14.5);
                      } else {
                        _initLocationAndViewport(showUnavailablePrompt: true);
                      }
                    },
                  ),
                ],
              ),
            ),
            ),
          ),

          // Map Layer Filter Bar
          Positioned(
            top: MediaQuery.paddingOf(context).top + 64,
            left: 0,
            right: 0,
            child: RadarLayerFilterBar(
              selected: _layerFilter,
              peopleCount: filteredUsers.length,
              eventsCount: eventsWithCoords.length,
              sitesCount: hubsWithCoords.length,
              beaconsCount: beacons.where((b) => b.hasCoordinates).length,
              onSelected: (f) => setState(() => _layerFilter = f),
            ),
          ),

          // Compact dynamic map attribution pill (OSM / Esri ToS)
          Positioned(
            right: 12,
            top: MediaQuery.paddingOf(context).top + 102,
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
            nearbyUsers: filteredUsers,
            beacons: beacons,
            myPosition: _hasGpsFix ? _myPosition : null,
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
