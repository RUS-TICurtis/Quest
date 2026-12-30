import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/core/widgets/in_app_badge.dart';
import 'package:quest/features/interaction/explore/presentation/games/anonymous_message_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/connect_four_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/friend_quest_challenge_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/mini_crossword_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/quick_draw_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/rock_paper_scissors_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/truth_or_dare_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/word_duel_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/would_you_rather_screen.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Full-screen Mini-games hub launched from "View all" on the Explore tab.
class MiniGamesScreen extends ConsumerWidget {
  const MiniGamesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final unreadQuestCount = (ref.watch(chatProvider).value?.threads ?? [])
        .where((t) => t.subtitle.contains('🎯 Friend quest:'))
        .fold<int>(0, (sum, t) => sum + t.unread);

    final games = [
      (
        title: 'Quests hub',
        subtitle: 'Challenge friends & track quests',
        icon: LucideIcons.target,
        accent: colors.questBlue,
        badgeCount: unreadQuestCount,
        builder: (_) => const FriendQuestChallengeScreen(),
      ),
      (
        title: 'Quest NGL',
        subtitle: 'Send messages anonymously',
        icon: LucideIcons.venetianMask,
        accent: const Color(0xFFEC4899),
        badgeCount: 0,
        builder: (_) => const AnonymousMessageScreen(),
      ),
      (
        title: 'Tic-Tac-Toe',
        subtitle: 'Play a quick match with a friend',
        icon: LucideIcons.grid3x3,
        accent: colors.questBlue,
        badgeCount: 0,
        builder: (_) => const TicTacToeScreen(),
      ),
      (
        title: 'Truth or Dare',
        subtitle: 'Pick a prompt and play together',
        icon: LucideIcons.flame,
        accent: colors.crimson,
        badgeCount: 0,
        builder: (_) => const TruthOrDareScreen(),
      ),
      (
        title: 'Connect 4',
        subtitle: 'Drop four in a row vs AI or 2P',
        icon: LucideIcons.circleDot,
        accent: colors.questBlue,
        badgeCount: 0,
        builder: (_) => const ConnectFourScreen(),
      ),
      (
        title: 'Would You Rather',
        subtitle: 'Vote on social dilemmas',
        icon: LucideIcons.scale,
        accent: const Color(0xFFEC4899),
        badgeCount: 0,
        builder: (_) => const WouldYouRatherScreen(),
      ),
      (
        title: 'Word Duel',
        subtitle: 'Guess the 5-letter word in 6 tries',
        icon: LucideIcons.type,
        accent: colors.emerald,
        badgeCount: 0,
        builder: (_) => const WordDuelScreen(),
      ),
      (
        title: 'Quick Draw',
        subtitle: 'Sketch prompts on a live canvas',
        icon: LucideIcons.paintbrush,
        accent: colors.amber,
        badgeCount: 0,
        builder: (_) => const QuickDrawScreen(),
      ),
      (
        title: 'Rock Paper Scissors',
        subtitle: 'Fast Best-of-5 duel',
        icon: LucideIcons.hand,
        accent: colors.crimson,
        badgeCount: 0,
        builder: (_) => const RockPaperScissorsScreen(),
      ),
      (
        title: 'Mini Crossword',
        subtitle: 'Solve a 5x5 crossword puzzle',
        icon: LucideIcons.grid2x2,
        accent: colors.questBlue,
        badgeCount: 0,
        builder: (_) => const MiniCrosswordScreen(),
      ),
    ];

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.5),
          child: FlatHairlineDivider(),
        ),
        title: Text(
          'Mini-games',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.only(bottom: 32),
        itemCount: games.length,
        separatorBuilder: (_, _) => const FlatHairlineDivider(indent: 72),
        itemBuilder: (context, index) {
          final game = games[index];
          return Material(
            color: colors.surface,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              leading: InAppBadge(
                count: game.badgeCount,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: game.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(game.icon, color: game.accent, size: 22),
                ),
              ),
              title: Text(
                game.title,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                game.subtitle,
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              ),
              trailing: Icon(
                LucideIcons.chevronRight,
                color: colors.textMuted,
                size: 18,
              ),
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: game.builder),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
