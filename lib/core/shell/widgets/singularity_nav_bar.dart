import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class SingularityNavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badgeCount;

  const SingularityNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badgeCount = 0,
  });
}

/// Pure-Dart Singularity-style bottom navigation bar.
///
/// Switching tabs collapses the previous tab's singularity and triggers a
/// 2-second gravitational-well pulse at the destination tab, with filled icons
/// when selected and outlined icons when unselected.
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

class _SingularityNavBarState extends State<SingularityNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  double _verticalDragAccum = 0.0;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..forward();
  }

  @override
  void didUpdateWidget(covariant SingularityNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _pulseController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      color: colors.background,
      child: SafeArea(
        top: false,
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: colors.border, width: 1),
            ),
          ),
          child: Row(
            children: List.generate(widget.items.length, (index) {
              final item = widget.items[index];
              final isSelected = index == widget.currentIndex;
              final accent = colors.questBlue;

              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (index != widget.currentIndex) {
                      HapticFeedback.lightImpact();
                    } else {
                      _pulseController.forward(from: 0.0);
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
                      SizedBox(
                        width: 60,
                        height: 34,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (isSelected)
                              AnimatedBuilder(
                                animation: _pulseController,
                                builder: (context, _) {
                                  final t = _pulseController.value;
                                  final wave = math.sin(t * math.pi * 4) * (1 - t);
                                  final scale = 0.92 + 0.14 * wave.abs();
                                  final glowAlpha = 0.22 + 0.22 * (1 - t);
                                  return Transform.scale(
                                    scale: scale,
                                    child: Container(
                                      width: 54,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        gradient: RadialGradient(
                                          colors: [
                                            accent.withValues(alpha: 0.32),
                                            accent.withValues(alpha: 0.10),
                                          ],
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: accent.withValues(alpha: glowAlpha),
                                            blurRadius: 12 + 8 * (1 - t),
                                            spreadRadius: 1.5 * (1 - t),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            Icon(
                              isSelected ? item.activeIcon : item.icon,
                              size: 22,
                              color: isSelected ? accent : colors.textMuted,
                            ),
                            if (item.badgeCount > 0)
                              Positioned(
                                right: 6,
                                top: 2,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    item.badgeCount > 99
                                        ? '99+'
                                        : '${item.badgeCount}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected ? accent : colors.textMuted,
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
    );
  }
}
