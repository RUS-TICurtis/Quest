import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/explore/presentation/games/online_game_invite_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TicTacToeScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String localMark;
  final String? opponentName;

  const TicTacToeScreen({
    super.key,
    this.onlineSessionId,
    this.localMark = 'X',
    this.opponentName,
  });

  bool get isOnlineMatch =>
      onlineSessionId != null && onlineSessionId!.isNotEmpty;

  @override
  ConsumerState<TicTacToeScreen> createState() => _TicTacToeScreenState();
}

class _TicTacToeScreenState extends ConsumerState<TicTacToeScreen> {
  static const _statePrefKey = 'quest_ttt_saved_state_v1';
  static const _historyPrefKey = 'quest_ttt_history_v1';

  final List<String?> _board = List.filled(9, null);
  bool _isXTurn = true;
  bool _vsAi = true;
  late String _localMark;
  String? _winner;
  List<int> _winLine = const [];
  int _xWins = 0;
  int _oWins = 0;
  int _draws = 0;
  final List<Map<String, dynamic>> _history = [];
  RealtimeChannel? _channel;
  bool _opponentJoined = false;

  String get _aiMark => _localMark == 'X' ? 'O' : 'X';

  @override
  void initState() {
    super.initState();
    _localMark = widget.localMark;
    _loadHistory();
    if (widget.isOnlineMatch) {
      _vsAi = false;
      _joinOnlineChannel();
    } else {
      _restoreSavedState();
    }
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_historyPrefKey) ?? const [];
      final parsed = raw
          .map((e) {
            try {
              return jsonDecode(e) as Map<String, dynamic>;
            } catch (_) {
              return null;
            }
          })
          .whereType<Map<String, dynamic>>()
          .toList();
      if (mounted) {
        setState(() {
          _history
            ..clear()
            ..addAll(parsed);
        });
      }
    } catch (_) {}
  }

  Future<void> _recordMatchHistory(String winner) async {
    final opponent = widget.isOnlineMatch
        ? (widget.opponentName ?? 'Friend')
        : (_vsAi ? 'Cortex AI' : 'Local 2P');
    final outcome = winner == 'Draw'
        ? 'Draw'
        : (winner == _localMark ? 'Won as $_localMark' : 'Lost as $_localMark');
    final entry = <String, dynamic>{
      'outcome': outcome,
      'opponent': opponent,
      'playedAt': DateTime.now().toIso8601String(),
    };
    _history.insert(0, entry);
    if (_history.length > 25) _history.removeRange(25, _history.length);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _historyPrefKey,
        _history.map((e) => jsonEncode(e)).toList(),
      );
    } catch (_) {}
  }

  void _showHistorySheet() {
    HapticFeedback.selectionClick();
    final colors = context.colors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.history, color: colors.questBlue, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Match History (${_history.length})',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_history.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text(
                      'No completed matches yet.',
                      style: TextStyle(color: colors.textMuted),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _history.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: colors.border),
                    itemBuilder: (_, i) {
                      final h = _history[i];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${h['outcome']} vs ${h['opponent']}',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          (h['playedAt']?.toString() ?? '').split('T').first,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _restoreSavedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_statePrefKey);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final savedBoard = (data['board'] as List?)
          ?.map((e) => e as String?)
          .toList();
      if (!mounted) return;
      setState(() {
        if (savedBoard != null && savedBoard.length == 9) {
          for (int i = 0; i < 9; i++) {
            _board[i] = savedBoard[i];
          }
        }
        _isXTurn = data['isXTurn'] as bool? ?? true;
        _vsAi = data['vsAi'] as bool? ?? true;
        _localMark = (data['localMark'] as String?) ?? 'X';
        _xWins = (data['xWins'] as num?)?.toInt() ?? 0;
        _oWins = (data['oWins'] as num?)?.toInt() ?? 0;
        _draws = (data['draws'] as num?)?.toInt() ?? 0;
        _winner = data['winner'] as String?;
      });
    } catch (_) {}
  }

  Future<void> _persistSavedState() async {
    if (widget.isOnlineMatch) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _statePrefKey,
        jsonEncode({
          'board': _board,
          'isXTurn': _isXTurn,
          'vsAi': _vsAi,
          'localMark': _localMark,
          'xWins': _xWins,
          'oWins': _oWins,
          'draws': _draws,
          'winner': _winner,
        }),
      );
    } catch (_) {}
  }

  void _swapMarks({bool broadcast = true}) {
    HapticFeedback.selectionClick();
    final isBoardEmpty = _board.every((c) => c == null);
    setState(() {
      _localMark = _localMark == 'X' ? 'O' : 'X';
    });
    _persistSavedState();
    if (widget.isOnlineMatch && broadcast) {
      _channel?.sendBroadcastMessage(
        event: 'swap',
        payload: {'senderMark': _localMark},
      );
    } else if (_vsAi && isBoardEmpty && _localMark == 'O' && _isXTurn) {
      Future.delayed(const Duration(milliseconds: 260), _makeAiMove);
    }
  }

  void _joinOnlineChannel() {
    final sessionId = widget.onlineSessionId;
    if (sessionId == null || sessionId.isEmpty) return;
    final client = Supabase.instance.client;
    final ch = client.channel('quest_game_ttt_$sessionId');
    ch
        .onBroadcast(
          event: 'move',
          callback: (payload) {
            final idx = (payload['index'] as num?)?.toInt();
            final mark = payload['mark'] as String?;
            if (idx == null || mark == null || idx < 0 || idx >= 9) return;
            if (!mounted || _board[idx] != null || _winner != null) return;
            HapticFeedback.lightImpact();
            setState(() {
              _opponentJoined = true;
              _board[idx] = mark;
              _isXTurn = mark != 'X';
              _evaluateBoard();
            });
          },
        )
        .onBroadcast(
          event: 'rematch',
          callback: (_) {
            if (!mounted) return;
            setState(() {
              _opponentJoined = true;
              _localMark = _localMark == 'X' ? 'O' : 'X';
              for (int i = 0; i < 9; i++) {
                _board[i] = null;
              }
              _isXTurn = true;
              _winner = null;
              _winLine = const [];
            });
          },
        )
        .onBroadcast(
          event: 'swap',
          callback: (_) {
            if (!mounted) return;
            setState(() {
              _opponentJoined = true;
              _localMark = _localMark == 'X' ? 'O' : 'X';
            });
          },
        )
        .onBroadcast(
          event: 'joined',
          callback: (_) {
            if (mounted && !_opponentJoined) {
              setState(() => _opponentJoined = true);
            }
          },
        )
        .subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        ch.sendBroadcastMessage(
          event: 'joined',
          payload: {'mark': widget.localMark},
        );
      }
    });
    _channel = ch;
  }

  @override
  void dispose() {
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }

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
    if (widget.isOnlineMatch) {
      final isMyTurn = (_localMark == 'X') == _isXTurn;
      if (!isMyTurn) return;
      HapticFeedback.selectionClick();
      setState(() {
        _board[index] = _localMark;
        _isXTurn = !_isXTurn;
        _evaluateBoard();
      });
      _channel?.sendBroadcastMessage(
        event: 'move',
        payload: {'index': index, 'mark': _localMark},
      );
      return;
    }

    if (_vsAi && (_localMark == 'X') != _isXTurn) return;

    HapticFeedback.selectionClick();
    setState(() {
      _board[index] = _isXTurn ? 'X' : 'O';
      _isXTurn = !_isXTurn;
      _evaluateBoard();
    });

    if (_vsAi && (_localMark == 'X') != _isXTurn && _winner == null) {
      Future.delayed(const Duration(milliseconds: 280), _makeAiMove);
    }
  }

  void _makeAiMove() {
    if (!mounted || _winner != null) return;
    final move = _findBestAiMove();
    if (move == -1) return;

    HapticFeedback.lightImpact();
    setState(() {
      _board[move] = _aiMark;
      _isXTurn = _aiMark != 'X';
      _evaluateBoard();
    });
  }

  int _findBestAiMove() {
    // 1. Win if possible
    for (final p in _winPatterns) {
      final idx = _findLineTarget(p, _aiMark);
      if (idx != -1) return idx;
    }
    // 2. Block player
    for (final p in _winPatterns) {
      final idx = _findLineTarget(p, _localMark);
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
        if (widget.isOnlineMatch && a == _localMark) {
          ref.read(userProvider.notifier).addXp(15);
        }
        _recordMatchHistory(a);
        _persistSavedState();
        return;
      }
    }
    if (!_board.contains(null)) {
      _winner = 'Draw';
      _draws++;
      if (widget.isOnlineMatch) {
        ref.read(userProvider.notifier).addXp(5);
      }
      _recordMatchHistory('Draw');
    }
    _persistSavedState();
  }

  void _resetRound() {
    HapticFeedback.selectionClick();
    setState(() {
      if (widget.isOnlineMatch) {
        _localMark = _localMark == 'X' ? 'O' : 'X';
      }
      _board.fillRange(0, 9, null);
      _isXTurn = true;
      _winner = null;
      _winLine = const [];
    });
    _persistSavedState();
    if (widget.isOnlineMatch) {
      _channel?.sendBroadcastMessage(event: 'rematch', payload: {});
    }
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
          widget.isOnlineMatch ? 'Tic-Tac-Toe Online' : 'Tic-Tac-Toe',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Match History',
            icon: Icon(
              LucideIcons.history,
              color: colors.textSecondary,
              size: 19,
            ),
            onPressed: _showHistorySheet,
          ),
          IconButton(
            tooltip: 'Swap X / O',
            icon: Icon(
              LucideIcons.arrowLeftRight,
              color: colors.textSecondary,
              size: 19,
            ),
            onPressed: () => _swapMarks(),
          ),
          if (!widget.isOnlineMatch)
            IconButton(
              tooltip: 'Play Online with Friend',
              icon: Icon(LucideIcons.userPlus, color: colors.questBlue, size: 20),
              onPressed: () => OnlineGameInviteSheet.show(
                context,
                gameTitle: 'Tic-Tac-Toe',
                gameSlug: 'tictactoe',
              ),
            ),
          if (!widget.isOnlineMatch)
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
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: (_opponentJoined ? Colors.green : colors.questBlue)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _opponentJoined
                        ? 'Live • You are $_localMark'
                        : 'Waiting • $_localMark',
                    style: TextStyle(
                      color: _opponentJoined ? Colors.greenAccent : colors.questBlue,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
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
