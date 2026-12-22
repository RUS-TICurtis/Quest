import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Compact in-app notification badge pill/dot that overlays [child].
class InAppBadge extends StatelessWidget {
  final Widget child;
  final int count;
  final bool showZero;

  const InAppBadge({
    super.key,
    required this.child,
    required this.count,
    this.showZero = false,
  });

  @override
  Widget build(BuildContext context) {
    if (count <= 0 && !showZero) return child;
    final colors = context.colors;
    final label = count > 99 ? '99+' : '$count';

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: -4,
          top: -4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
            decoration: BoxDecoration(
              color: colors.crimson,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.background, width: 1.5),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
