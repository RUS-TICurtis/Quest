import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Bottom sheet for secondary feed video actions (Copy link, Message creator,
/// Report, or Delete own experience).
class FeedOptionsSheet extends StatelessWidget {
  final CreatorVideo video;
  final bool isOwnVideo;
  final VoidCallback onViewProfile;
  final VoidCallback? onMessageCreator;
  final Future<void> Function()? onDeleteVideo;

  const FeedOptionsSheet({
    super.key,
    required this.video,
    required this.isOwnVideo,
    required this.onViewProfile,
    this.onMessageCreator,
    this.onDeleteVideo,
  });

  static Future<void> show(
    BuildContext context, {
    required CreatorVideo video,
    required bool isOwnVideo,
    required VoidCallback onViewProfile,
    VoidCallback? onMessageCreator,
    Future<void> Function()? onDeleteVideo,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => FeedOptionsSheet(
        video: video,
        isOwnVideo: isOwnVideo,
        onViewProfile: onViewProfile,
        onMessageCreator: onMessageCreator,
        onDeleteVideo: onDeleteVideo,
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'Delete Experience?',
          style: TextStyle(color: colors.textPrimary),
        ),
        content: Text(
          'This removes the video from the feed permanently. This action cannot be undone.',
          style: TextStyle(color: colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(
              'Delete',
              style: TextStyle(
                color: colors.crimson,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      Navigator.pop(context);
      await onDeleteVideo?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, 12, 8, bottomPad > 0 ? 8 : 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: Icon(LucideIcons.link, color: colors.textPrimary),
              title: Text(
                'Copy Link',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () async {
                HapticFeedback.lightImpact();
                await Clipboard.setData(
                  ClipboardData(
                    text: 'https://qwst.run/experience/${video.id}',
                  ),
                );
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Experience link copied'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                }
              },
            ),
            ListTile(
              leading: Icon(LucideIcons.user, color: colors.textPrimary),
              title: Text(
                isOwnVideo ? 'View Your Profile' : 'View Creator Profile',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.pop(context);
                onViewProfile();
              },
            ),
            if (!isOwnVideo && onMessageCreator != null)
              ListTile(
                leading:
                    Icon(LucideIcons.messageCircle, color: colors.questBlue),
                title: Text(
                  'Message @${video.creatorUsername ?? "creator"}',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                  onMessageCreator!();
                },
              ),
            if (isOwnVideo && onDeleteVideo != null)
              ListTile(
                leading: Icon(LucideIcons.trash2, color: colors.crimson),
                title: Text(
                  'Delete Experience',
                  style: TextStyle(
                    color: colors.crimson,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  HapticFeedback.mediumImpact();
                  _confirmDelete(context);
                },
              )
            else
              ListTile(
                leading: Icon(LucideIcons.flag, color: colors.crimson),
                title: Text(
                  'Report Experience',
                  style: TextStyle(
                    color: colors.crimson,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Thanks for the report. Our moderation team will review it.',
                      ),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
