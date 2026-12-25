import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/world/radar/data/quest_place.dart';
import 'package:quest/features/world/radar/data/radar_location_service.dart';
import 'package:url_launcher/url_launcher.dart';

/// Interactive preview sheet shown when tapping an Event Site, Meeting Site,
/// or Beacon pin on the Radar map, with native Maps Directions handoff.
class RadarPlacePreviewSheet extends StatelessWidget {
  final QuestPlace place;
  final LatLng? myPosition;
  final String? primaryActionLabel;
  final VoidCallback? onPrimaryAction;

  const RadarPlacePreviewSheet({
    super.key,
    required this.place,
    this.myPosition,
    this.primaryActionLabel,
    this.onPrimaryAction,
  });

  static Future<void> show(
    BuildContext context, {
    required QuestPlace place,
    LatLng? myPosition,
    String? primaryActionLabel,
    VoidCallback? onPrimaryAction,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => RadarPlacePreviewSheet(
        place: place,
        myPosition: myPosition,
        primaryActionLabel: primaryActionLabel,
        onPrimaryAction: onPrimaryAction,
      ),
    );
  }

  static Future<void> openDirections(double lat, double lng, String label) async {
    final encoded = Uri.encodeComponent(label);
    final Uri uri;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      uri = Uri.parse('geo:$lat,$lng?q=$lat,$lng($encoded)');
    } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      uri = Uri.parse('https://maps.apple.com/?ll=$lat,$lng&q=$encoded');
    } else {
      uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
      );
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Color _accentFor(AppColorsExtension colors) {
    switch (place.type) {
      case QuestPlaceType.beacon:
        return AppColors.coral;
      case QuestPlaceType.meetingSite:
        return colors.emerald;
      case QuestPlaceType.event:
      case QuestPlaceType.gathering:
      case QuestPlaceType.customPin:
        return colors.questBlue;
    }
  }

  IconData _iconFor() {
    switch (place.type) {
      case QuestPlaceType.beacon:
        return LucideIcons.radio;
      case QuestPlaceType.meetingSite:
        return LucideIcons.building2;
      case QuestPlaceType.event:
      case QuestPlaceType.gathering:
        return LucideIcons.calendar;
      case QuestPlaceType.customPin:
        return LucideIcons.mapPin;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = _accentFor(colors);
    final distLabel = myPosition != null
        ? RadarLocationService.formatDistance(
            RadarLocationService.distanceMeters(myPosition!, place.point),
          )
        : null;

    return SafeArea(
      top: false,
      child: Padding(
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
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_iconFor(), color: accent, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place.title,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          place.type.label,
                          ?distLabel,
                          if (place.scheduleLabel != null &&
                              place.scheduleLabel!.isNotEmpty)
                            place.scheduleLabel!,
                        ].join(' • '),
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (place.subtitle.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                place.subtitle,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
            if (place.address != null && place.address!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(LucideIcons.mapPin, size: 13, color: colors.textMuted),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      place.address!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.textPrimary,
                      side: BorderSide(color: colors.border),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      openDirections(place.lat, place.lng, place.title);
                    },
                    icon: const Icon(LucideIcons.navigation, size: 16),
                    label: const Text(
                      'Directions',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (primaryActionLabel != null && onPrimaryAction != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        HapticFeedback.mediumImpact();
                        Navigator.pop(context);
                        onPrimaryAction!();
                      },
                      child: Text(
                        primaryActionLabel!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
