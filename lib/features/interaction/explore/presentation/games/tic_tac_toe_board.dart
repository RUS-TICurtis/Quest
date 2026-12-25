import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class TicTacToeBoard extends StatelessWidget {
  final List<String?> board;
  final List<int> winningCells;
  final ValueChanged<int> onTap;

  const TicTacToeBoard({
    super.key,
    required this.board,
    required this.winningCells,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AspectRatio(
      aspectRatio: 1,
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        itemCount: 9,
        itemBuilder: (context, index) {
          final mark = board[index];
          final isWinningCell = winningCells.contains(index);
          return GestureDetector(
            onTap: () => onTap(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              decoration: BoxDecoration(
                color: isWinningCell
                    ? colors.questBlue.withValues(alpha: 0.22)
                    : colors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isWinningCell ? colors.questBlue : colors.border,
                  width: isWinningCell ? 2 : 1,
                ),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final glyphSize =
                      (constraints.maxWidth * 0.48).clamp(22.0, 48.0);
                  return Center(
                    child: Text(
                      mark ?? '',
                      style: TextStyle(
                        fontSize: glyphSize,
                        fontWeight: FontWeight.w900,
                        color: mark == 'X' ? colors.questBlue : colors.crimson,
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
