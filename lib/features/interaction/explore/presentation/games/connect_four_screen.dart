import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/explore/data/mini_game_xp_guard.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/game_session_header_bar.dart';

/// 7x6 Connect 4 mini-game (vs Computer, 2-Player, or live chat room).
class ConnectFourScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String? peerName;
  final bool isSpectator;

  const ConnectFourScreen({
    super.key,
    this.onlineSessionId,
    this.peerName,
    this.isSpectator = false,
  });

  @override
  ConsumerState<ConnectFourScreen> createState() => _ConnectFourScreenState();
}

class _ConnectFourScreenState extends ConsumerState<ConnectFourScreen> {
  static const int _rows = 6;
  static const int _cols = 7;

  // 0 = empty, 1 = Player 1 (Blue), 2 = Player 2 / AI (Coral)
  late List<List<int>> _grid;
  int _turn = 1;
  int _winner = 0; // 0 = playing, 1/2 = winner, 3 = draw
  bool _vsAi = true;
  int _p1Wins = 0;
  int _p2Wins = 0;

  @override
  void initState() {
    super.initState();
    _resetBoard();
  }

  void _resetBoard() {
    _grid = List.generate(_rows, (_) => List.filled(_cols, 0));
    _turn = 1;
    _winner = 0;
  }

  int _dropRow(int col) {
    for (var r = _rows - 1; r >= 0; r--) {
      if (_grid[r][col] == 0) return r;
    }
    return -1;
  }

  bool _checkWin(int player) {
    const dirs = [
      [0, 1],
      [1, 0],
      [1, 1],
      [1, -1],
    ];
    for (var r = 0; r < _rows; r++) {
      for (var c = 0; c < _cols; c++) {
        if (_grid[r][c] != player) continue;
        for (final d in dirs) {
          var count = 1;
          for (var step = 1; step < 4; step++) {
            final nr = r + d[0] * step;
            final nc = c + d[1] * step;
            if (nr < 0 || nr >= _rows || nc < 0 || nc >= _cols) break;
            if (_grid[nr][nc] != player) break;
            count++;
          }
          if (count == 4) return true;
        }
      }
    }
    return false;
  }

  bool _isFull() => _grid[0].every((cell) => cell != 0);

  void _playColumn(int col) {
    if (_winner != 0) return;
    if (_vsAi && _turn == 2) return;
    final row = _dropRow(col);
    if (row == -1) return;

    HapticFeedback.selectionClick();
    setState(() {
      _grid[row][col] = _turn;
      if (_checkWin(_turn)) {
        _winner = _turn;
        if (_turn == 1) {
          _p1Wins++;
          _grantWinXp();
        } else {
          _p2Wins++;
        }
        HapticFeedback.mediumImpact();
      } else if (_isFull()) {
        _winner = 3;
      } else {
        _turn = _turn == 1 ? 2 : 1;
      }
    });

    if (_vsAi && _winner == 0 && _turn == 2) {
      Future.delayed(const Duration(milliseconds: 360), _playAiMove);
    }
  }

  void _playAiMove() {
    if (!mounted || _winner != 0 || _turn != 2) return;
    final validCols = [
      for (var c = 0; c < _cols; c++)
        if (_dropRow(c) != -1) c,
    ];
    if (validCols.isEmpty) return;

    // 1. Win if possible; 2. Block player; 3. Prefer center/random
    int chosen = validCols[Random().nextInt(validCols.length)];
    var foundWin = false;
    for (final c in validCols) {
      final r = _dropRow(c);
      _grid[r][c] = 2;
      final wins = _checkWin(2);
      _grid[r][c] = 0;
      if (wins) {
        chosen = c;
        foundWin = true;
        break;
      }
    }
    if (!foundWin) {
      for (final c in validCols) {
        final r = _dropRow(c);
        _grid[r][c] = 1;
        final blocks = _checkWin(1);
        _grid[r][c] = 0;
        if (blocks) {
          chosen = c;
          break;
        }
      }
    }

    final row = _dropRow(chosen);
    if (row == -1) return;
    setState(() {
      _grid[row][chosen] = 2;
      if (_checkWin(2)) {
        _winner = 2;
        _p2Wins++;
        HapticFeedback.mediumImpact();
      } else if (_isFull()) {
        _winner = 3;
      } else {
        _turn = 1;
      }
    });
  }

  Future<void> _grantWinXp() async {
    final xp = await MiniGameXpGuard.claimXp(15);
    if (xp > 0 && mounted) {
      ref.read(userProvider.notifier).addXp(xp);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final statusText = switch (_winner) {
      1 => _vsAi ? 'You win!' : 'Blue wins!',
      2 => _vsAi ? 'Computer wins' : 'Coral wins!',
      3 => 'Draw!',
      _ => _turn == 1
          ? (_vsAi ? 'Your turn' : 'Blue’s turn')
          : (_vsAi ? 'Computer thinking…' : 'Coral’s turn'),
    };

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        title: const Text('Connect 4', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          TextButton(
            onPressed: () => setState(() {
              _vsAi = !_vsAi;
              _p1Wins = 0;
              _p2Wins = 0;
              _resetBoard();
            }),
            child: Text(_vsAi ? 'vs AI' : '2P'),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              GameSessionHeaderBar(
                sessionId: widget.onlineSessionId,
                gameTitle: 'Connect 4',
                gameSlug: 'connect-four',
                peerName: widget.peerName,
                isSpectator: widget.isSpectator,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ScoreBadge(label: _vsAi ? 'You' : 'Blue', value: _p1Wins, color: colors.questBlue),
                  _ScoreBadge(label: _vsAi ? 'AI' : 'Coral', value: _p2Wins, color: colors.crimson),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                statusText,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: _cols / _rows,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        children: List.generate(_rows, (r) {
                          return Expanded(
                            child: Row(
                              children: List.generate(_cols, (c) {
                                final cell = _grid[r][c];
                                final discColor = cell == 1
                                    ? colors.questBlue
                                    : cell == 2
                                        ? colors.crimson
                                        : colors.background;
                                return Expanded(
                                  child: GestureDetector(
                                    onTap: () => _playColumn(c),
                                    child: Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 180),
                                        decoration: BoxDecoration(
                                          color: discColor,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: colors.border.withValues(alpha: 0.6),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(_resetBoard);
                  },
                  icon: const Icon(LucideIcons.rotateCcw, size: 18),
                  label: const Text('New Round'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreBadge extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _ScoreBadge({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 14),
      ),
    );
  }
}
