import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/room_info_shared_tabs.dart';

/// Compact telemetry strip shown on My Pocket and 1-on-1 chat profile screens.
class PocketTelemetryCard extends StatelessWidget {
  final String title;
  final IconData titleIcon;
  final int totalMessages;
  final RoomSharedContent shared;
  final int totalLocalBytes;

  const PocketTelemetryCard({
    super.key,
    this.title = 'Pocket Overview',
    this.titleIcon = LucideIcons.bookmark,
    required this.totalMessages,
    required this.shared,
    required this.totalLocalBytes,
  });

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).round()} KB';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(titleIcon, size: 16, color: colors.questBlue),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.questBlue.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  totalLocalBytes > 0
                      ? _formatBytes(totalLocalBytes)
                      : '$totalMessages saved',
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _StatCell(
                icon: LucideIcons.stickyNote,
                value: '$totalMessages',
                label: 'Items',
                color: colors.questBlue,
              ),
              _StatCell(
                icon: LucideIcons.image,
                value: '${shared.media.length}',
                label: 'Media',
                color: const Color(0xFF10B981),
              ),
              _StatCell(
                icon: LucideIcons.fileText,
                value: '${shared.files.length}',
                label: 'Files',
                color: const Color(0xFFF59E0B),
              ),
              _StatCell(
                icon: LucideIcons.link,
                value: '${shared.links.length}',
                label: 'Links',
                color: const Color(0xFF8B5CF6),
              ),
              _StatCell(
                icon: LucideIcons.mic,
                value: '${shared.voice.length}',
                label: 'Voice',
                color: const Color(0xFFEC4899),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const _StatCell({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: colors.textMuted,
            fontSize: 10.5,
          ),
        ),
      ],
    );
  }
}
