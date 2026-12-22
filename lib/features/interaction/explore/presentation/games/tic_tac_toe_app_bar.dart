import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class TicTacToeAppBar extends StatelessWidget implements PreferredSizeWidget {
  final bool isOnline;
  final bool isOnlineReady;
  final bool opponentJoined;
  final String localMark;
  final String? opponentName;
  final bool vsAi;
  final VoidCallback onHistory;
  final VoidCallback onSwap;
  final VoidCallback onInvite;
  final ValueChanged<bool> onModeChanged;

  const TicTacToeAppBar({
    super.key,
    required this.isOnline,
    required this.isOnlineReady,
    required this.opponentJoined,
    required this.localMark,
    required this.opponentName,
    required this.vsAi,
    required this.onHistory,
    required this.onSwap,
    required this.onInvite,
    required this.onModeChanged,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppBar(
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
        IconButton(
          tooltip: 'History',
          icon: Icon(
            LucideIcons.history,
            color: colors.textSecondary,
            size: 19,
          ),
          onPressed: onHistory,
        ),
        IconButton(
          tooltip: 'Swap marks',
          icon: Icon(
            LucideIcons.arrowLeftRight,
            color: colors.textSecondary,
            size: 19,
          ),
          onPressed: onSwap,
        ),
        if (!isOnline)
          IconButton(
            tooltip: 'Play online',
            icon: Icon(LucideIcons.userPlus, color: colors.questBlue, size: 20),
            onPressed: onInvite,
          ),
        if (!isOnline)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ChoiceChip(
              label: Text(vsAi ? 'AI' : '2 players'),
              selected: vsAi,
              selectedColor: colors.questBlue,
              labelStyle: TextStyle(
                color: vsAi ? Colors.white : colors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              onSelected: onModeChanged,
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: Text(
                !isOnlineReady
                    ? 'Connecting…'
                    : opponentJoined
                    ? 'Playing • $localMark'
                    : 'Waiting • $localMark',
                style: TextStyle(
                  color: opponentJoined ? colors.questBlue : colors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
