import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/share/app_share_bridge.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/stories/data/story_draft_payload.dart';

/// Share sheet for a user's Quest NGL link with Copy Link, in-app Story,
/// and external app picker actions.
class NglShareLinkSheet extends StatelessWidget {
  final String link;

  const NglShareLinkSheet({super.key, required this.link});

  static Future<void> show({
    required BuildContext context,
    required String link,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => NglShareLinkSheet(link: link),
    );
  }

  Future<void> _copyLink(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: link));
    HapticFeedback.lightImpact();
    if (!context.mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Link copied')),
    );
  }

  void _shareToStory(BuildContext context) {
    HapticFeedback.selectionClick();
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push(
      '/create-story',
      extra: StoryDraftPayload(
        initialTitle: 'Ask me anything',
        initialCaption: 'Send me an anonymous note\n$link',
        initialGradientIndex: 4,
        isAnonymousQna: true,
      ),
    );
  }

  Future<void> _shareExternal(BuildContext context) async {
    HapticFeedback.mediumImpact();
    final shared = await AppShareBridge.shareOutbound(
      title: 'Quest NGL',
      text: 'Send me an anonymous note\n$link',
    );
    if (!context.mounted) return;
    if (shared) {
      Navigator.of(context).pop();
      return;
    }
    await _copyLink(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Share link',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
                child: Text(
                  link,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: Icon(LucideIcons.link, color: colors.questBlue),
                title: Text(
                  'Copy link',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () => _copyLink(context),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(
                  LucideIcons.sparkles,
                  color: Color(0xFFEC4899),
                ),
                title: Text(
                  'Share to Story',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () => _shareToStory(context),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: Icon(LucideIcons.share2, color: colors.textPrimary),
                title: Text(
                  'More apps',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () => _shareExternal(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
