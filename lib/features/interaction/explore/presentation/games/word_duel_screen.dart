import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/explore/data/mini_game_xp_guard.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/game_session_header_bar.dart';

/// 5-letter Word Duel (Wordle-style) mini-game.
class WordDuelScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String? peerName;
  final bool isSpectator;

  const WordDuelScreen({
    super.key,
    this.onlineSessionId,
    this.peerName,
    this.isSpectator = false,
  });

  @override
  ConsumerState<WordDuelScreen> createState() => _WordDuelScreenState();
}

class _WordDuelScreenState extends ConsumerState<WordDuelScreen> {
  static const _words = [
    'QUEST', 'STAGE', 'SPARK', 'GUILD', 'RADAR', 'TRIBE', 'VOICE',
    'STORY', 'BEACH', 'TRAIL', 'CAMPUS', 'FLAME', 'CROWD', 'PIXEL',
  ];

  late String _target;
  final List<String> _guesses = [];
  String _current = '';
  bool _won = false;

  @override
  void initState() {
    super.initState();
    _newGame();
  }

  void _newGame() {
    final fiveLetter = _words.where((w) => w.length == 5).toList();
    _target = fiveLetter[Random().nextInt(fiveLetter.length)];
    _guesses.clear();
    _current = '';
    _won = false;
  }

  bool get _isOver => _won || _guesses.length >= 6;

  void _onKey(String key) {
    if (_isOver) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (key == 'DEL') {
        if (_current.isNotEmpty) {
          _current = _current.substring(0, _current.length - 1);
        }
      } else if (key == 'GO') {
        if (_current.length == 5) {
          _guesses.add(_current);
          if (_current == _target) {
            _won = true;
            _grantXp();
          }
          _current = '';
        }
      } else if (_current.length < 5) {
        _current += key;
      }
    });
  }

  Future<void> _grantXp() async {
    final xp = await MiniGameXpGuard.claimXp(20);
    if (xp > 0 && mounted) {
      ref.read(userProvider.notifier).addXp(xp);
    }
  }

  Color _cellColor(String guess, int col, dynamic colors) {
    final ch = guess[col];
    if (_target[col] == ch) return colors.emerald as Color;
    if (_target.contains(ch)) return colors.amber as Color;
    return colors.card as Color;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const rows = [
      ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
      ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'],
      ['GO', 'Z', 'X', 'C', 'V', 'B', 'N', 'M', 'DEL'],
    ];

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        title: const Text('Word Duel', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'New Word',
            icon: const Icon(LucideIcons.rotateCcw, size: 20),
            onPressed: () => setState(_newGame),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              GameSessionHeaderBar(
                sessionId: widget.onlineSessionId,
                gameTitle: 'Word Duel',
                gameSlug: 'word-duel',
                peerName: widget.peerName,
                isSpectator: widget.isSpectator,
              ),
              if (_isOver)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    _won ? 'You got it! $_target' : 'Word was $_target',
                    style: TextStyle(
                      color: _won ? colors.emerald : colors.crimson,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(6, (r) {
                    final submitted = r < _guesses.length;
                    final word = submitted
                        ? _guesses[r]
                        : (r == _guesses.length ? _current : '');
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(5, (c) {
                          final letter = c < word.length ? word[c] : '';
                          final bg = submitted
                              ? _cellColor(word, c, colors)
                              : colors.surface;
                          return Container(
                            width: 48,
                            height: 48,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: submitted ? bg : colors.border,
                              ),
                            ),
                            child: Text(
                              letter,
                              style: TextStyle(
                                color: submitted ? Colors.white : colors.textPrimary,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          );
                        }),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 10),
              ...rows.map(
                (row) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: row.map((k) {
                      final wide = k.length > 1;
                      return Expanded(
                        flex: wide ? 2 : 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _onKey(k),
                            child: Container(
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: wide ? colors.questBlue : colors.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: colors.border),
                              ),
                              child: Text(
                                k,
                                style: TextStyle(
                                  color: wide ? Colors.white : colors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: wide ? 12 : 14,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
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
