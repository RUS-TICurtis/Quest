import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class TicTacToeScreen extends StatefulWidget {
  const TicTacToeScreen({super.key});

  @override
  State<TicTacToeScreen> createState() => _TicTacToeScreenState();
}

class _TicTacToeScreenState extends State<TicTacToeScreen> {
  final List<String?> _board = List.filled(9, null);
  bool _isXTurn = true;
  bool _vsAi = true;
  String? _winner;
  List<int> _winLine = const [];
  int _xWins = 0;
  int _oWins = 0;
  int _draws = 0;

  static const _winPatterns = [
    [0, 1, 2],
    [3, 4, 5],
    [6, 7, 8],
    [0, 3, 6],
    [1, 4, 7],
    [2, 5, 8],
    [0, 4, 8],
    [2, 4, 6],
  ];

  void _tapCell(int index) {
    if (_board[index] != null || _winner != null) return;
    if (_vsAi && !_isXTurn) return;

    HapticFeedback.selectionClick();
    setState(() {
      _board[index] = _isXTurn ? 'X' : 'O';
      _isXTurn = !_isXTurn;
      _evaluateBoard();
    });

    if (_vsAi && !_isXTurn && _winner == null) {
      Future.delayed(const Duration(milliseconds: 280), _makeAiMove);
    }
  }

  void _makeAiMove() {
    if (!mounted || _winner != null) return;
    final move = _findBestAiMove();
    if (move == -1) return;

    HapticFeedback.lightImpact();
    setState(() {
      _board[move] = 'O';
      _isXTurn = true;
      _evaluateBoard();
    });
  }

  int _findBestAiMove() {
    // 1. Win if possible
    for (final p in _winPatterns) {
      final idx = _findLineTarget(p, 'O');
      if (idx != -1) return idx;
    }
    // 2. Block X
    for (final p in _winPatterns) {
      final idx = _findLineTarget(p, 'X');
      if (idx != -1) return idx;
    }
    // 3. Center
    if (_board[4] == null) return 4;
    // 4. Random available
    final open = <int>[];
    for (int i = 0; i < 9; i++) {
      if (_board[i] == null) open.add(i);
    }
    if (open.isEmpty) return -1;
    return open[Random().nextInt(open.length)];
  }

  int _findLineTarget(List<int> pattern, String mark) {
    int count = 0;
    int empty = -1;
    for (final idx in pattern) {
      if (_board[idx] == mark) {
        count++;
      } else if (_board[idx] == null) {
        empty = idx;
      }
    }
    return count == 2 && empty != -1 ? empty : -1;
  }

  void _evaluateBoard() {
    for (final p in _winPatterns) {
      final a = _board[p[0]];
      if (a != null && a == _board[p[1]] && a == _board[p[2]]) {
        _winner = a;
        _winLine = p;
        if (a == 'X') {
          _xWins++;
        } else {
          _oWins++;
        }
        HapticFeedback.mediumImpact();
        return;
      }
    }
    if (!_board.contains(null)) {
      _winner = 'Draw';
      _draws++;
    }
  }

  void _resetRound() {
    HapticFeedback.selectionClick();
    setState(() {
      _board.fillRange(0, 9, null);
      _isXTurn = true;
      _winner = null;
      _winLine = const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Tic-Tac-Toe',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ChoiceChip(
              label: Text(_vsAi ? 'vs Cortex' : '2 Players'),
              selected: _vsAi,
              selectedColor: colors.questBlue,
              labelStyle: TextStyle(
                color: _vsAi ? Colors.white : colors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (v) {
                setState(() {
                  _vsAi = v;
                  _xWins = 0;
                  _oWins = 0;
                  _draws = 0;
                });
                _resetRound();
              },
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _ScorePill(label: 'You (X)', count: _xWins, color: colors.questBlue),
                _ScorePill(label: 'Draws', count: _draws, color: colors.textMuted),
                _ScorePill(
                  label: _vsAi ? 'Cortex (O)' : 'Player O',
                  count: _oWins,
                  color: colors.crimson,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              _winner == null
                  ? (_isXTurn ? "X's Turn" : (_vsAi ? 'Cortex is thinking…' : "O's Turn"))
                  : (_winner == 'Draw' ? "It's a Draw!" : '$_winner Wins!'),
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: 9,
                    itemBuilder: (context, i) {
                      final mark = _board[i];
                      final isWinCell = _winLine.contains(i);
                      return GestureDetector(
                        onTap: () => _tapCell(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          decoration: BoxDecoration(
                            color: isWinCell
                                ? colors.questBlue.withValues(alpha: 0.22)
                                : colors.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isWinCell ? colors.questBlue : colors.border,
                              width: isWinCell ? 2 : 1,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              mark ?? '',
                              style: TextStyle(
                                fontSize: 44,
                                fontWeight: FontWeight.w900,
                                color: mark == 'X'
                                    ? colors.questBlue
                                    : colors.crimson,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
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
                onPressed: _resetRound,
                icon: const Icon(LucideIcons.rotateCcw, size: 18),
                label: const Text(
                  'New Round',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScorePill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _ScorePill({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$count',
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
