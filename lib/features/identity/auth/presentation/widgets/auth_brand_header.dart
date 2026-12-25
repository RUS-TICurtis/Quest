import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/quest_brand_mark.dart';

/// Shared Quest brand lockup shown at the top of sign-in and sign-up screens.
class AuthBrandHeader extends StatelessWidget {
  const AuthBrandHeader({super.key, required this.subtitle});

  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const QuestBrandMark(
          size: 52,
          borderRadius: 16,
          padding: 6,
          glow: true,
        ),
        const SizedBox(height: 14),
        Text(
          'Quest',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: context.colors.textPrimary,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: TextStyle(fontSize: 14, color: context.colors.textSecondary),
        ),
      ],
    );
  }
}
