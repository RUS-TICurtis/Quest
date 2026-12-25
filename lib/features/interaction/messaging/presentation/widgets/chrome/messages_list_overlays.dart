import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Empty-state view for the Connect chat list (no conversations or no matches).
class MessagesEmptyState extends StatelessWidget {
  final bool isSearching;

  const MessagesEmptyState({
    super.key,
    required this.isSearching,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: colors.questBlue.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isSearching ? LucideIcons.searchX : LucideIcons.messageCircle,
                size: 36,
                color: colors.questBlue,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              isSearching
                  ? 'No Matching Conversations'
                  : 'No Conversations Yet',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isSearching
                  ? 'Try searching with a different term or username.'
                  : 'Start a chat, join a community, or explore nearby.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            if (!isSearching)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.questBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  context.push('/connect/user_discovery');
                },
                icon: const Icon(LucideIcons.userSearch, size: 18),
                label: const Text(
                  'Find People',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Floating AI Coach + New Message / New Story action buttons for [MessagesScreen].
class MessagesFabColumn extends StatelessWidget {
  final bool isStoriesTab;
  final VoidCallback onOpenAiCoach;

  const MessagesFabColumn({
    super.key,
    required this.isStoriesTab,
    required this.onOpenAiCoach,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloatingActionButton.small(
          heroTag: 'ai_coach',
          backgroundColor: colors.questBlue,
          elevation: 3,
          onPressed: () {
            HapticFeedback.lightImpact();
            onOpenAiCoach();
          },
          child: Image.asset(
            'assets/images/cortex_mascot.png',
            width: 24,
            height: 24,
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(height: 8),
        FloatingActionButton.small(
          heroTag: 'new_message',
          tooltip: isStoriesTab ? 'New story' : 'New chat',
          backgroundColor: colors.questBlue,
          elevation: 3,
          onPressed: () {
            HapticFeedback.lightImpact();
            context.push(isStoriesTab ? '/create' : '/connect/new_message');
          },
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.82, end: 1.0).animate(anim),
                child: child,
              ),
            ),
            child: Icon(
              isStoriesTab ? LucideIcons.camera : LucideIcons.pencil,
              key: ValueKey(isStoriesTab ? 'story_cam' : 'chat_pen'),
              color: Colors.white,
              size: 18,
            ),
          ),
        ),
      ],
    );
  }
}
