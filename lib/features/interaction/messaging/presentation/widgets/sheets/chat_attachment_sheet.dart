import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class ChatAttachmentSheet extends StatelessWidget {
  final VoidCallback onPickGallery;
  final VoidCallback onCreatePoll;

  const ChatAttachmentSheet({
    super.key,
    required this.onPickGallery,
    required this.onCreatePoll,
  });

  static Future<void> show({
    required BuildContext context,
    required VoidCallback onPickGallery,
    required VoidCallback onCreatePoll,
  }) {
    HapticFeedback.lightImpact();
    final colors = context.colors;
    return showModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ChatAttachmentSheet(
        onPickGallery: () {
          Navigator.pop(ctx);
          onPickGallery();
        },
        onCreatePoll: () {
          Navigator.pop(ctx);
          onCreatePoll();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.textMuted.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildOption(
                  colors: colors,
                  icon: LucideIcons.images,
                  color: colors.questBlue,
                  label: 'Gallery',
                  onTap: onPickGallery,
                ),
                _buildOption(
                  colors: colors,
                  icon: LucideIcons.barChart2,
                  color: AppColors.gold,
                  label: 'Poll',
                  onTap: onCreatePoll,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOption({
    required AppColorsExtension colors,
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 26),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
