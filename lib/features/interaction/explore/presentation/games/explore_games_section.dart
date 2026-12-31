import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/in_app_badge.dart';
import 'package:quest/features/interaction/explore/presentation/games/anonymous_message_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/friend_quest_challenge_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/mini_games_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/truth_or_dare_screen.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Compact horizontal mini-games launcher for the Explore screen.
class ExploreGamesSection extends ConsumerWidget {
  const ExploreGamesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final unreadQuestCount = (ref.watch(chatProvider).value?.threads ?? [])
        .where((t) => t.subtitle.contains('🎯 Friend quest:'))
        .fold<int>(0, (sum, t) => sum + t.unread);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Mini-games',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MiniGamesScreen(),
                    ),
                  );
                },
                child: Text(
                  'View all',
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 68,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _GameCard(
                title: 'Quest HQ',
                subtitle: 'Challenge friends',
                icon: LucideIcons.target,
                accent: colors.questBlue,
                badgeCount: unreadQuestCount,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const FriendQuestChallengeScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(width: 6),
              _GameCard(
                title: 'Quest NGL',
                subtitle: 'Send messages anonymously',
                icon: LucideIcons.venetianMask,
                accent: const Color(0xFFEC4899),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AnonymousMessageScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(width: 6),
              _GameCard(
                title: 'Tic-Tac-Toe',
                subtitle: 'Play a friend',
                icon: LucideIcons.grid3x3,
                accent: colors.questBlue,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const TicTacToeScreen()),
                  );
                },
              ),
              const SizedBox(width: 6),
              _GameCard(
                title: 'Truth or Dare',
                subtitle: 'Pick a prompt',
                icon: LucideIcons.flame,
                accent: colors.crimson,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const TruthOrDareScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GameCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final int badgeCount;
  final VoidCallback onTap;

  const _GameCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 128,
        child: Row(
          children: [
            InAppBadge(
              count: badgeCount,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: accent, size: 18),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
