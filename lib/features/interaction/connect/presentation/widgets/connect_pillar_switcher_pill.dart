import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/connect/data/connect_tab_provider.dart';

/// Compact floating glass pill anchored right-aligned above the Connect bottom
/// nav icon, displaying `[Chats | Guilds | Events | Radar]` with the active
/// pillar highlighted in Quest Blue.
class ConnectPillarSwitcherPill extends StatelessWidget {
  final int activeIndex;
  final int unreadChatsCount;
  final ValueChanged<int> onSelect;

  const ConnectPillarSwitcherPill({
    super.key,
    required this.activeIndex,
    required this.onSelect,
    this.unreadChatsCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: colors.border.withValues(alpha: 0.85),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.32),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: ConnectPillar.values.map((pillar) {
              final isSelected = pillar.index == activeIndex;
              final showUnread =
                  pillar == ConnectPillar.chats && unreadChatsCount > 0;

              return MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(pillar.index);
                  },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected ? colors.questBlue : Colors.transparent,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        pillar.icon,
                        size: 14.5,
                        color: isSelected ? Colors.white : colors.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        pillar.title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color:
                              isSelected ? Colors.white : colors.textSecondary,
                        ),
                      ),
                      if (showUnread) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4.5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Colors.white.withValues(alpha: 0.24)
                                : colors.crimson,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            unreadChatsCount > 99
                                ? '99+'
                                : '$unreadChatsCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

/// Subtle 4-dot indicator placed beside the Connect AppBar title so the user
/// always sees which pillar is active and knows the AppBar is horizontally
/// swipeable (`Chats ↔ Guilds ↔ Events ↔ Radar`).
class ConnectPillarDots extends StatelessWidget {
  final int activeIndex;
  final int count;

  const ConnectPillarDots({
    super.key,
    required this.activeIndex,
    this.count = 4,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        final isActive = i == activeIndex;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          margin: EdgeInsets.only(right: i == count - 1 ? 0 : 4),
          width: isActive ? 14 : 4.5,
          height: 4.5,
          decoration: BoxDecoration(
            color: isActive
                ? colors.questBlue
                : colors.textMuted.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}

