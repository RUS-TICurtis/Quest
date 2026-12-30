import 'dart:math';

enum TicTacToeDifficulty { easy, smart }

const List<List<int>> ticTacToeWinPatterns = [
  [0, 1, 2],
  [3, 4, 5],
  [6, 7, 8],
  [0, 3, 6],
  [1, 4, 7],
  [2, 5, 8],
  [0, 4, 8],
  [2, 4, 6],
];

/// Computes the next AI move for [aiMark] on [board].
///
/// - [TicTacToeDifficulty.easy]: occasional random open cell, otherwise blocks/wins.
/// - [TicTacToeDifficulty.smart]: optimal Minimax play (unbeatable).
int computeTicTacToeAiMove({
  required List<String?> board,
  required String aiMark,
  required String humanMark,
  required TicTacToeDifficulty difficulty,
}) {
  final open = <int>[];
  for (var i = 0; i < 9; i++) {
    if (board[i] == null) open.add(i);
  }
  if (open.isEmpty) return -1;

  if (difficulty == TicTacToeDifficulty.easy) {
    final rng = Random();
    if (rng.nextDouble() < 0.45) {
      return open[rng.nextInt(open.length)];
    }
    for (final p in ticTacToeWinPatterns) {
      final win = _findTwoInRow(board, p, aiMark);
      if (win != -1) return win;
    }
    for (final p in ticTacToeWinPatterns) {
      final block = _findTwoInRow(board, p, humanMark);
      if (block != -1) return block;
    }
    return open[rng.nextInt(open.length)];
  }

  // Optimal Minimax
  var bestScore = -1000;
  var bestMove = open.first;
  for (final idx in open) {
    board[idx] = aiMark;
    final score = _minimax(board, 0, false, aiMark, humanMark);
    board[idx] = null;
    if (score > bestScore) {
      bestScore = score;
      bestMove = idx;
    }
  }
  return bestMove;
}

int _minimax(
  List<String?> board,
  int depth,
  bool isMaximizing,
  String aiMark,
  String humanMark,
) {
  final winner = _checkWinner(board);
  if (winner == aiMark) return 10 - depth;
  if (winner == humanMark) return depth - 10;
  if (!board.contains(null)) return 0;

  if (isMaximizing) {
    var best = -1000;
    for (var i = 0; i < 9; i++) {
      if (board[i] == null) {
        board[i] = aiMark;
        best = max(best, _minimax(board, depth + 1, false, aiMark, humanMark));
        board[i] = null;
      }
    }
    return best;
  } else {
    var best = 1000;
    for (var i = 0; i < 9; i++) {
      if (board[i] == null) {
        board[i] = humanMark;
        best = min(best, _minimax(board, depth + 1, true, aiMark, humanMark));
        board[i] = null;
      }
    }
    return best;
  }
}

String? _checkWinner(List<String?> board) {
  for (final p in ticTacToeWinPatterns) {
    final a = board[p[0]];
    if (a != null && a == board[p[1]] && a == board[p[2]]) return a;
  }
  return null;
}

int _findTwoInRow(List<String?> board, List<int> pattern, String mark) {
  var count = 0;
  var empty = -1;
  for (final idx in pattern) {
    if (board[idx] == mark) {
      count++;
    } else if (board[idx] == null) {
      empty = idx;
    }
  }
  return count == 2 && empty != -1 ? empty : -1;
}
