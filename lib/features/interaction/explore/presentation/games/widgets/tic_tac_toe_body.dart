import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_ai.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_board.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_score_pill.dart';

/// Main centered game body for [TicTacToeScreen]: score pills, optional AI
/// difficulty selector, turn status headline, board grid, and new-round CTA.
class TicTacToeBody extends StatelessWidget {
  final String playerLabel;
  final String opponentLabel;
  final int playerScore;
  final int draws;
  final int opponentScore;
  final bool showDifficulty;
  final TicTacToeDifficulty aiDifficulty;
  final ValueChanged<TicTacToeDifficulty> onDifficultyChanged;
  final String turnLabel;
  final List<String?> board;
  final List<int> winningCells;
  final ValueChanged<int> onCellTap;
  final VoidCallback? onNewRound;

  const TicTacToeBody({
    super.key,
    required this.playerLabel,
    required this.opponentLabel,
    required this.playerScore,
    required this.draws,
    required this.opponentScore,
    required this.showDifficulty,
    required this.aiDifficulty,
    required this.onDifficultyChanged,
    required this.turnLabel,
    required this.board,
    required this.winningCells,
    required this.onCellTap,
    required this.onNewRound,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TicTacToeScorePill(
                    label: playerLabel,
                    count: playerScore,
                    color: colors.questBlue,
                  ),
                  TicTacToeScorePill(
                    label: 'Draws',
                    count: draws,
                    color: colors.textMuted,
                  ),
                  TicTacToeScorePill(
                    label: opponentLabel,
                    count: opponentScore,
                    color: colors.crimson,
                  ),
                ],
              ),
              if (showDifficulty) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ChoiceChip(
                      label: const Text('Easy AI'),
                      selected: aiDifficulty == TicTacToeDifficulty.easy,
                      onSelected: (_) =>
                          onDifficultyChanged(TicTacToeDifficulty.easy),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Smart AI'),
                      selected: aiDifficulty == TicTacToeDifficulty.smart,
                      onSelected: (_) =>
                          onDifficultyChanged(TicTacToeDifficulty.smart),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Text(
                turnLabel,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: Center(
                  child: TicTacToeBoard(
                    board: board,
                    winningCells: winningCells,
                    onTap: onCellTap,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.questBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: onNewRound,
                  icon: const Icon(LucideIcons.rotateCcw, size: 18),
                  label: const Text(
                    'New round',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
