import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class SingularityNavItem {
  final IconData icon;
  final IconData activeIcon;
  final Widget? iconWidget;
  final Widget? activeIconWidget;
  final String label;
  final int badgeCount;

  const SingularityNavItem({
    required this.icon,
    required this.activeIcon,
    this.iconWidget,
    this.activeIconWidget,
    required this.label,
    this.badgeCount = 0,
  });
}

/// Rounded-top, flat tonal bottom navigation bar with a `64×32dp` stadium
/// selection pill, outlined-to-filled icon transition, and cutout unread
/// badge capsules. Preserves all existing icons and gesture callbacks.
class SingularityNavBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final ValueChanged<int>? onLongPress;
  final void Function(int index, int delta)? onVerticalStep;
  final List<SingularityNavItem> items;

  const SingularityNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.onLongPress,
    this.onVerticalStep,
    required this.items,
  });

  @override
  State<SingularityNavBar> createState() => _SingularityNavBarState();
}

class _SingularityNavBarState extends State<SingularityNavBar> {
  double _verticalDragAccum = 0.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bgColor = colors.surface;
    final pillColor = colors.questBlue.withValues(alpha: 0.16);
    final activeColor = colors.questBlue;
    final inactiveColor = colors.textMuted;

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(
          top: BorderSide(
            color: colors.border.withValues(alpha: 0.45),
            width: 0.6,
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 76,
            child: Row(
              children: List.generate(widget.items.length, (index) {
                final item = widget.items[index];
                final isSelected = index == widget.currentIndex;

                return Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (!isSelected) {
                        HapticFeedback.selectionClick();
                      }
                      widget.onTap(index);
                    },
                    onLongPress: widget.onLongPress != null
                        ? () => widget.onLongPress!(index)
                        : null,
                    onVerticalDragStart: widget.onVerticalStep != null
                        ? (_) => _verticalDragAccum = 0.0
                        : null,
                    onVerticalDragUpdate: widget.onVerticalStep != null
                        ? (details) {
                            _verticalDragAccum += details.delta.dy;
                            if (_verticalDragAccum <= -22.0) {
                              _verticalDragAccum = 0.0;
                              widget.onVerticalStep!(index, 1);
                            } else if (_verticalDragAccum >= 22.0) {
                              _verticalDragAccum = 0.0;
                              widget.onVerticalStep!(index, -1);
                            }
                          }
                        : null,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          width: 64,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isSelected ? pillColor : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 150),
                                child: (isSelected
                                            ? item.activeIconWidget
                                            : item.iconWidget) !=
                                        null
                                    ? IconTheme(
                                        key: ValueKey(isSelected),
                                        data: IconThemeData(
                                          size: 27,
                                          color: isSelected
                                              ? activeColor
                                              : inactiveColor,
                                        ),
                                        child: isSelected
                                            ? item.activeIconWidget!
                                            : item.iconWidget!,
                                      )
                                    : Icon(
                                        isSelected
                                            ? item.activeIcon
                                            : item.icon,
                                        key: ValueKey(isSelected),
                                        size: 27,
                                        color: isSelected
                                            ? activeColor
                                            : inactiveColor,
                                      ),
                              ),
                              if (item.badgeCount > 0)
                                Positioned(
                                  top: 1,
                                  right: 11,
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 18,
                                      minHeight: 18,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                    ),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: activeColor,
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(
                                        color: bgColor,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Text(
                                      item.badgeCount > 99
                                          ? '99+'
                                          : '${item.badgeCount}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        height: 1.0,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? activeColor : inactiveColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
