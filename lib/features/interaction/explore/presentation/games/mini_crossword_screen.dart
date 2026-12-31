import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/explore/data/mini_game_xp_guard.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/game_session_header_bar.dart';

/// Compact 5x5 Mini Crossword puzzle screen.
class MiniCrosswordScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String? peerName;
  final bool isSpectator;

  const MiniCrosswordScreen({
    super.key,
    this.onlineSessionId,
    this.peerName,
    this.isSpectator = false,
  });

  @override
  ConsumerState<MiniCrosswordScreen> createState() =>
      _MiniCrosswordScreenState();
}

class _MiniCrosswordScreenState extends ConsumerState<MiniCrosswordScreen> {
  // 5x5 solution ('#' = black square)
  static const List<String> _solution = [
    'QUEST',
    'U#N#R',
    'I#G#A',
    'Z#L#I',
    'S#S#L',
  ];

  static const _acrossClues = [
    '1A. Social app for real-world connection (5)',
  ];
  static const _downClues = [
    '1D. Trivia challenge (5)',
    '3D. Anonymous Q&A links (4)',
    '5D. Outdoor path for a hike (5)',
  ];

  late List<List<String>> _entries;
  int _selRow = 0;
  int _selCol = 0;
  bool _solved = false;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _entries = List.generate(
      5,
      (r) => List.generate(5, (c) => _solution[r][c] == '#' ? '#' : ''),
    );
    _selRow = 0;
    _selCol = 0;
    _solved = false;
  }

  void _typeLetter(String letter) {
    if (_solved || _solution[_selRow][_selCol] == '#') return;
    HapticFeedback.selectionClick();
    setState(() {
      _entries[_selRow][_selCol] = letter == 'DEL' ? '' : letter;
      _checkSolved();
    });
  }

  Future<void> _checkSolved() async {
    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        if (_entries[r][c] != _solution[r][c]) return;
      }
    }
    _solved = true;
    HapticFeedback.mediumImpact();
    final xp = await MiniGameXpGuard.claimXp(20);
    if (xp > 0 && mounted) {
      ref.read(userProvider.notifier).addXp(xp);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const keys = [
      ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
      ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'],
      ['Z', 'X', 'C', 'V', 'B', 'N', 'M', 'DEL'],
    ];

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        title: const Text('Mini Crossword', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Reset',
            icon: const Icon(LucideIcons.rotateCcw, size: 20),
            onPressed: () => setState(_reset),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              GameSessionHeaderBar(
                sessionId: widget.onlineSessionId,
                gameTitle: 'Mini Crossword',
                gameSlug: 'mini-crossword',
                peerName: widget.peerName,
                isSpectator: widget.isSpectator,
              ),
              if (_solved)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Puzzle solved! +20 XP',
                    style: TextStyle(
                      color: colors.emerald,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              SizedBox(
                width: 260,
                height: 260,
                child: Column(
                  children: List.generate(5, (r) {
                    return Expanded(
                      child: Row(
                        children: List.generate(5, (c) {
                          final isBlock = _solution[r][c] == '#';
                          final selected = r == _selRow && c == _selCol;
                          return Expanded(
                            child: GestureDetector(
                              onTap: isBlock
                                  ? null
                                  : () => setState(() {
                                        _selRow = r;
                                        _selCol = c;
                                      }),
                              child: Container(
                                margin: const EdgeInsets.all(2),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isBlock
                                      ? Colors.black54
                                      : selected
                                          ? colors.questBlue.withValues(alpha: 0.28)
                                          : colors.surface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: selected ? colors.questBlue : colors.border,
                                    width: selected ? 2 : 1,
                                  ),
                                ),
                                child: isBlock
                                    ? null
                                    : Text(
                                        _entries[r][c],
                                        style: TextStyle(
                                          color: colors.textPrimary,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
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
              const SizedBox(height: 14),
              Expanded(
                child: ListView(
                  children: [
                    Text('Across', style: TextStyle(color: colors.questBlue, fontWeight: FontWeight.w700)),
                    ..._acrossClues.map((c) => Text(c, style: TextStyle(color: colors.textSecondary, fontSize: 13))),
                    const SizedBox(height: 8),
                    Text('Down', style: TextStyle(color: colors.questBlue, fontWeight: FontWeight.w700)),
                    ..._downClues.map((c) => Text(c, style: TextStyle(color: colors.textSecondary, fontSize: 13))),
                  ],
                ),
              ),
              ...keys.map(
                (row) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: row.map((k) {
                      return Expanded(
                        flex: k == 'DEL' ? 2 : 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _typeLetter(k),
                            child: Container(
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: colors.border),
                              ),
                              child: Text(
                                k,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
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
