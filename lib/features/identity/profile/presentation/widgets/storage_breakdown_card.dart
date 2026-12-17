import 'package:flutter/material.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Formats a byte count into a compact human-readable label (e.g. `12.4 MB`).
String formatStorageBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  double value = bytes.toDouble();
  int unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  final formatted =
      unitIndex == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
  return '$formatted ${units[unitIndex]}';
}

class _StorageSegment {
  final String label;
  final int bytes;
  final Color color;

  const _StorageSegment({
    required this.label,
    required this.bytes,
    required this.color,
  });
}

/// Visual segmented bar and tabular-number breakdown of Quest's local storage.
class StorageBreakdownCard extends StatelessWidget {
  final Map<QuestMediaCategory, int> breakdown;
  final String displayRootPath;
  final bool isLoading;

  const StorageBreakdownCard({
    super.key,
    required this.breakdown,
    required this.displayRootPath,
    this.isLoading = false,
  });

  int _sum(List<QuestMediaCategory> categories) {
    int total = 0;
    for (final c in categories) {
      total += breakdown[c] ?? 0;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final segments = [
      _StorageSegment(
        label: 'Photos & Videos',
        bytes: _sum([
          QuestMediaCategory.images,
          QuestMediaCategory.video,
          QuestMediaCategory.gifs,
          QuestMediaCategory.wallpaper,
        ]),
        color: colors.questBlue,
      ),
      _StorageSegment(
        label: 'Voice Notes & Audio',
        bytes: _sum([QuestMediaCategory.voiceNotes, QuestMediaCategory.audio]),
        color: colors.emerald,
      ),
      _StorageSegment(
        label: 'Documents & Stickers',
        bytes: _sum([
          QuestMediaCategory.documents,
          QuestMediaCategory.stickers,
          QuestMediaCategory.profilePhotos,
        ]),
        color: const Color(0xFF8B5CF6),
      ),
      _StorageSegment(
        label: 'Stories & Cache',
        bytes: _sum([
          QuestMediaCategory.stories,
          QuestMediaCategory.thumbs,
          QuestMediaCategory.links,
          QuestMediaCategory.shared,
        ]),
        color: colors.gold,
      ),
      _StorageSegment(
        label: 'Backups & Databases',
        bytes: _sum([
          QuestMediaCategory.backups,
          QuestMediaCategory.databases,
        ]),
        color: Colors.cyanAccent.shade400,
      ),
      _StorageSegment(
        label: 'Trash',
        bytes: _sum([QuestMediaCategory.trash]),
        color: colors.crimson,
      ),
    ];

    final totalBytes = segments.fold<int>(0, (sum, s) => sum + s.bytes);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Quest Local Storage',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (isLoading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.questBlue,
                  ),
                )
              else
                Text(
                  formatStorageBytes(totalBytes),
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            displayRootPath,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 12,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 16),
          // Segmented usage bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: 10,
              color: colors.surface,
              child: totalBytes <= 0
                  ? const SizedBox.expand()
                  : Row(
                      children: segments
                          .where((s) => s.bytes > 0)
                          .map(
                            (s) => Expanded(
                              flex: (s.bytes * 1000 ~/ totalBytes).clamp(1, 1000),
                              child: Container(color: s.color),
                            ),
                          )
                          .toList(),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          ...segments.map(
            (s) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: s.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.label,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    formatStorageBytes(s.bytes),
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
