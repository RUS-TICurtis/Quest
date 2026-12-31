import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/data/game_session_provider.dart';
import 'package:quest/features/interaction/explore/data/mini_game_xp_guard.dart';
import 'package:quest/features/interaction/explore/data/tic_tac_toe_history_store.dart';
import 'package:quest/features/interaction/explore/data/tic_tac_toe_state_store.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_ai.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_app_bar.dart';
import 'package:quest/features/interaction/explore/presentation/games/game_realtime.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_history_sheet.dart';
import 'package:quest/features/interaction/explore/presentation/games/online_game_invite_sheet.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_rules.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_turn_label.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/tic_tac_toe_body.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TicTacToeScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String? inviteId;
  final String localMark;
  final String? opponentName;
  final bool isSpectator;

  const TicTacToeScreen({
    super.key,
    this.onlineSessionId,
    this.inviteId,
    this.localMark = 'X',
    this.opponentName,
    this.isSpectator = false,
  });

  bool get isOnlineMatch =>
      onlineSessionId != null && onlineSessionId!.isNotEmpty;

  @override
  ConsumerState<TicTacToeScreen> createState() => _TicTacToeScreenState();
}

class _TicTacToeScreenState extends ConsumerState<TicTacToeScreen> {
  final List<String?> _board = List.filled(9, null);
  bool _isXTurn = true;
  bool _vsAi = true;
  TicTacToeDifficulty _aiDifficulty = TicTacToeDifficulty.smart;
  late String _localMark;
  String? _winner;
  List<int> _winLine = const [];
  int _xWins = 0;
  int _oWins = 0;
  int _draws = 0;
  final TicTacToeHistoryStore _historyStore = TicTacToeHistoryStore();
  final TicTacToeStateStore _stateStore = TicTacToeStateStore();
  RealtimeChannel? _channel;
  bool _opponentJoined = false;
  bool _isOnlineReady = false;
  bool _isSendingOnlineEvent = false;
  bool _inviteCompletionSent = false;
  int _roundNumber = 0;
  Timer? _joinAnnouncementTimer;
  Timer? _aiMoveTimer;

  String get _aiMark => _localMark == 'X' ? 'O' : 'X';

  void _scheduleAiMoveIfNeeded({int delayMs = 260}) {
    _aiMoveTimer?.cancel();
    if (!_vsAi || widget.isOnlineMatch || _winner != null || _aiMark != (_isXTurn ? 'X' : 'O')) {
      return;
    }
    _aiMoveTimer = Timer(Duration(milliseconds: delayMs), _makeAiMove);
  }

  @override
  void initState() {
    super.initState();
    _localMark = widget.localMark;
    unawaited(_loadHistory());
    if (widget.isOnlineMatch) {
      _vsAi = false;
      _joinOnlineChannel();
    } else {
      _restoreSavedState();
    }
  }

  Future<void> _loadHistory() async {
    await _historyStore.load();
    if (mounted) setState(() {});
  }

  Future<void> _recordMatchHistory(String winner) async {
    final opponent = widget.isOnlineMatch
        ? (widget.opponentName ?? 'Friend')
        : (_vsAi ? 'Computer' : '2 players');
    await _historyStore.add(
      winner: winner,
      localMark: _localMark,
      opponent: opponent,
    );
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
      builder: (_) => TicTacToeHistorySheet(
        history: List.unmodifiable(_historyStore.entries),
      ),
    );
  }

  Future<void> _restoreSavedState() async {
    final data = await _stateStore.load();
    if (data == null || !mounted) return;
    try {
      final savedBoard = (data['board'] as List?)
          ?.map((e) => e as String?)
          .toList();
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
      _scheduleAiMoveIfNeeded(delayMs: 280);
    } catch (error) {
      debugPrint('[TicTacToeScreen] Restore game error: $error');
    }
  }

  Future<void> _persistSavedState() async {
    if (widget.isOnlineMatch) return;
    await _stateStore.save({
      'board': _board,
      'isXTurn': _isXTurn,
      'vsAi': _vsAi,
      'localMark': _localMark,
      'xWins': _xWins,
      'oWins': _oWins,
      'draws': _draws,
      'winner': _winner,
    });
  }

  Future<void> _swapMarks() async {
    if (widget.isSpectator) return;
    HapticFeedback.selectionClick();
    final isBoardEmpty = _board.every((c) => c == null);
    if (!isBoardEmpty || _winner != null) {
      _showMessage('You can only switch sides before the first move.');
      return;
    }
    if (widget.isOnlineMatch) {
      if (_isSendingOnlineEvent) return;
      if (!_isOnlineReady) {
        _showMessage('Connecting…');
        return;
      }
      if (!_opponentJoined) {
        _showMessage('Waiting for your friend.');
        return;
      }
      final nextMark = _localMark == 'X' ? 'O' : 'X';
      setState(() => _isSendingOnlineEvent = true);
      final sent = await _broadcastOnlineEvent('swap', {
        'senderMark': nextMark,
        'round': _roundNumber,
      });
      if (!mounted) return;
      setState(() {
        _isSendingOnlineEvent = false;
        if (sent) {
          _localMark = nextMark;
          final tmp = _xWins;
          _xWins = _oWins;
          _oWins = tmp;
        }
      });
      return;
    }

    setState(() {
      _localMark = _localMark == 'X' ? 'O' : 'X';
      if (_vsAi) {
        final tmp = _xWins;
        _xWins = _oWins;
        _oWins = tmp;
      }
    });
    _persistSavedState();
    _scheduleAiMoveIfNeeded(delayMs: 260);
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
            final round = (payload['round'] as num?)?.toInt();
            if (idx == null ||
                mark == null ||
                !isValidRemoteTicTacToeMove(
                  index: idx,
                  mark: mark,
                  round: round,
                  currentRound: _roundNumber,
                  localMark: _localMark,
                  isXTurn: _isXTurn,
                )) {
              return;
            }
            if (!mounted || _board[idx] != null || _winner != null) return;
            HapticFeedback.lightImpact();
            setState(() {
              _opponentJoined = true;
              _joinAnnouncementTimer?.cancel();
              _joinAnnouncementTimer = null;
              _board[idx] = mark;
              _isXTurn = mark != 'X';
              _evaluateBoard();
            });
          },
        )
        .onBroadcast(
          event: 'rematch',
          callback: (payload) {
            final round = (payload['round'] as num?)?.toInt();
            if (!mounted || round == null || round <= _roundNumber) return;
            setState(() {
              _opponentJoined = true;
              _joinAnnouncementTimer?.cancel();
              _joinAnnouncementTimer = null;
              _roundNumber = round;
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
          callback: (payload) {
            final senderMark = payload['senderMark'] as String?;
            final round = (payload['round'] as num?)?.toInt();
            if (!mounted ||
                _board.any((c) => c != null) ||
                _winner != null ||
                (senderMark != 'X' && senderMark != 'O') ||
                senderMark != _localMark ||
                round != _roundNumber) {
              return;
            }
            setState(() {
              _opponentJoined = true;
              _joinAnnouncementTimer?.cancel();
              _joinAnnouncementTimer = null;
              _localMark = _localMark == 'X' ? 'O' : 'X';
              final tmp = _xWins;
              _xWins = _oWins;
              _oWins = tmp;
            });
          },
        )
        .onBroadcast(
          event: 'joined',
          callback: (_) {
            if (!mounted) return;
            if (!_opponentJoined) {
              setState(() {
                _opponentJoined = true;
                _joinAnnouncementTimer?.cancel();
                _joinAnnouncementTimer = null;
              });
            }
            // Acknowledge so the peer never stays stuck waiting
            unawaited(
              _broadcastOnlineEvent('joined_ack', {
                'mark': _localMark,
                'round': _roundNumber,
              }),
            );
          },
        )
        .onBroadcast(
          event: 'joined_ack',
          callback: (_) {
            if (mounted && !_opponentJoined) {
              setState(() {
                _opponentJoined = true;
                _joinAnnouncementTimer?.cancel();
                _joinAnnouncementTimer = null;
              });
            }
          },
        )
        .subscribe((status, _) {
          if (!mounted) return;
          if (status == RealtimeSubscribeStatus.subscribed) {
            setState(() => _isOnlineReady = true);
            _announceOnlineJoin();
          } else if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut ||
              status == RealtimeSubscribeStatus.closed) {
            setState(() => _isOnlineReady = false);
            _showMessage("Couldn't connect. Try again.");
          }
        });
    _channel = ch;
  }

  void _announceOnlineJoin() {
    Future<void> announce() async {
      try {
        await sendGameBroadcast(
          _channel,
          event: 'joined',
          payload: {'mark': _localMark, 'round': _roundNumber},
        );
      } catch (error) {
        debugPrint('[TicTacToeScreen] Join notice error: $error');
      }
    }

    unawaited(announce());
    _joinAnnouncementTimer?.cancel();
    _joinAnnouncementTimer = Timer.periodic(const Duration(seconds: 3), (
      timer,
    ) {
      if (!mounted || _opponentJoined) {
        timer.cancel();
        _joinAnnouncementTimer = null;
      } else {
        unawaited(announce());
      }
    });
  }

  Future<bool> _broadcastOnlineEvent(
    String event,
    Map<String, dynamic> payload,
  ) async {
    try {
      await sendGameBroadcast(_channel, event: event, payload: payload);
      return true;
    } catch (error) {
      debugPrint('[TicTacToeScreen] Game update error: $error');
      if (mounted) _showMessage("Couldn't update the game. Try again.");
      return false;
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _aiMoveTimer?.cancel();
    _joinAnnouncementTimer?.cancel();
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }

  Future<void> _tapCell(int index) async {
    if (widget.isSpectator ||
        _board[index] != null ||
        _winner != null ||
        _isSendingOnlineEvent) {
      return;
    }
    if (widget.isOnlineMatch) {
      if (!_isOnlineReady) {
        _showMessage('Connecting…');
        return;
      }
      if (!_opponentJoined) {
        _showMessage('Waiting for your friend.');
        return;
      }
      final isMyTurn = (_localMark == 'X') == _isXTurn;
      if (!isMyTurn) return;
      HapticFeedback.selectionClick();
      setState(() => _isSendingOnlineEvent = true);
      final sent = await _broadcastOnlineEvent('move', {
        'index': index,
        'mark': _localMark,
        'round': _roundNumber,
      });
      if (!mounted) return;
      setState(() {
        _isSendingOnlineEvent = false;
        if (sent) {
          _board[index] = _localMark;
          _isXTurn = !_isXTurn;
          _evaluateBoard();
        }
      });
      return;
    }

    if (_vsAi && (_localMark == 'X') != _isXTurn) return;

    HapticFeedback.selectionClick();
    setState(() {
      _board[index] = _isXTurn ? 'X' : 'O';
      _isXTurn = !_isXTurn;
      _evaluateBoard();
    });

    _scheduleAiMoveIfNeeded(delayMs: 280);
  }

  void _makeAiMove() {
    _aiMoveTimer = null;
    if (!mounted ||
        _winner != null ||
        !_vsAi ||
        widget.isOnlineMatch ||
        _aiMark != (_isXTurn ? 'X' : 'O')) {
      return;
    }
    final move = _findBestAiMove();
    if (move == -1) return;

    HapticFeedback.lightImpact();
    setState(() {
      _board[move] = _aiMark;
      _isXTurn = _aiMark != 'X';
      _evaluateBoard();
    });
  }

  int _findBestAiMove() => computeTicTacToeAiMove(
    board: _board,
    aiMark: _aiMark,
    humanMark: _localMark,
    difficulty: _aiDifficulty,
  );

  void _evaluateBoard() {
    for (final p in ticTacToeWinPatterns) {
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
        _completeInvite();
        unawaited(_recordMatchHistory(a));
        _persistSavedState();
        return;
      }
    }
    if (!_board.contains(null)) {
      _winner = 'Draw';
      _draws++;
      if (widget.isOnlineMatch) {
        unawaited(() async {
          final granted = await MiniGameXpGuard.claimXp(5);
          if (granted > 0 && mounted) {
            ref.read(userProvider.notifier).addXp(granted);
          }
        }());
      }
      _completeInvite();
      unawaited(_recordMatchHistory('Draw'));
    }
    _persistSavedState();
  }

  void _completeInvite() {
    final sessionId = widget.onlineSessionId;
    if (sessionId != null && sessionId.isNotEmpty && _winner != null) {
      final summary = _winner == 'Draw' ? 'Draw' : '$_winner won';
      unawaited(
        ref.read(gameSessionRepositoryProvider).finishSession(
              sessionId: sessionId,
              resultSummary: summary,
            ),
      );
    }
    final inviteId = widget.inviteId;
    if (inviteId == null || _inviteCompletionSent) return;
    _inviteCompletionSent = true;
    unawaited(() async {
      try {
        await Supabase.instance.client.rpc(
          'complete_game_invite',
          params: {'p_invite_id': inviteId},
        );
      } catch (error) {
        debugPrint('[TicTacToeScreen] Complete invite failed: $error');
      }
    }());
  }

  Future<void> _resetRound() async {
    if (widget.isSpectator) return;
    HapticFeedback.selectionClick();
    if (widget.isOnlineMatch) {
      if (_isSendingOnlineEvent || !_isOnlineReady) {
        if (!_isOnlineReady) _showMessage('Connecting…');
        return;
      }
      if (!_opponentJoined) {
        _showMessage('Waiting for your friend.');
        return;
      }
      final nextRound = _roundNumber + 1;
      setState(() => _isSendingOnlineEvent = true);
      final sent = await _broadcastOnlineEvent('rematch', {'round': nextRound});
      if (!mounted) return;
      setState(() {
        _isSendingOnlineEvent = false;
        if (!sent) return;
        _roundNumber = nextRound;
        _localMark = _localMark == 'X' ? 'O' : 'X';
        final tmp = _xWins;
        _xWins = _oWins;
        _oWins = tmp;
        _board.fillRange(0, 9, null);
        _isXTurn = true;
        _winner = null;
        _winLine = const [];
      });
      return;
    }

    _aiMoveTimer?.cancel();
    setState(() {
      _board.fillRange(0, 9, null);
      _isXTurn = true;
      _winner = null;
      _winLine = const [];
    });
    _persistSavedState();
    _scheduleAiMoveIfNeeded(delayMs: 280);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final localWins = _localMark == 'X' ? _xWins : _oWins;
    final opponentWins = _localMark == 'X' ? _oWins : _xWins;
    final playerLabel = widget.isOnlineMatch || _vsAi
        ? 'You ($_localMark)'
        : 'Player X';
    final opponentLabel = widget.isOnlineMatch
        ? widget.opponentName ?? 'Friend'
        : _vsAi
        ? 'Computer ($_aiMark)'
        : 'Player O';

    return Scaffold(
      backgroundColor: colors.background,
      appBar: TicTacToeAppBar(
        isOnline: widget.isOnlineMatch,
        isOnlineReady: _isOnlineReady,
        opponentJoined: _opponentJoined,
        localMark: _localMark,
        opponentName: widget.opponentName,
        vsAi: _vsAi,
        onHistory: _showHistorySheet,
        onSwap: _swapMarks,
        onInvite: () => OnlineGameInviteSheet.show(
          context,
          gameTitle: 'Tic-Tac-Toe',
          gameSlug: 'tictactoe',
        ),
        onModeChanged: (value) {
          setState(() {
            _vsAi = value;
            _xWins = 0;
            _oWins = 0;
            _draws = 0;
          });
          _resetRound();
        },
      ),
      body: TicTacToeBody(
        playerLabel: playerLabel,
        opponentLabel: opponentLabel,
        playerScore: _vsAi || widget.isOnlineMatch ? localWins : _xWins,
        draws: _draws,
        opponentScore: _vsAi || widget.isOnlineMatch ? opponentWins : _oWins,
        showDifficulty: _vsAi && !widget.isOnlineMatch,
        aiDifficulty: _aiDifficulty,
        onDifficultyChanged: (d) => setState(() => _aiDifficulty = d),
        turnLabel: ticTacToeTurnLabel(
          winner: _winner,
          isOnline: widget.isOnlineMatch,
          vsAi: _vsAi,
          localMark: _localMark,
          isXTurn: _isXTurn,
        ),
        board: _board,
        winningCells: _winLine,
        onCellTap: _tapCell,
        onNewRound: _isSendingOnlineEvent ? null : _resetRound,
      ),
    );
  }
}
