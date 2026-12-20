import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Hairline `0.5dp` divider following `.agents/skills/messaging-native-ui/SKILL.md`.
class FlatHairlineDivider extends StatelessWidget {
  final double indent;
  final double endIndent;

  const FlatHairlineDivider({
    super.key,
    this.indent = 0,
    this.endIndent = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 0.5,
      thickness: 0.5,
      indent: indent,
      endIndent: endIndent,
      color: context.colors.border.withValues(alpha: 0.45),
    );
  }
}

/// Recessed `10dp` horizontal band separating full-bleed flat sections
/// (Telegram / WhatsApp settings pattern).
class FlatSectionBand extends StatelessWidget {
  final double height;

  const FlatSectionBand({super.key, this.height = 10});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const FlatHairlineDivider(),
        Container(
          height: height,
          width: double.infinity,
          color: colors.background,
        ),
        const FlatHairlineDivider(),
      ],
    );
  }
}

/// Compact section header label placed at the top of a full-bleed flat section.
class FlatSectionHeader extends StatelessWidget {
  final String text;
  final Color? color;

  const FlatSectionHeader(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      color: colors.surface,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Text(
        text,
        style: TextStyle(
          color: color ?? colors.questBlue,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Full-bleed flat tonal section container (no outer margin, no border radius,
/// no drop shadow) with optional `0.5dp` hairline dividers between children.
class FlatSection extends StatelessWidget {
  final List<Widget> children;
  final bool showDividers;
  final double dividerIndent;

  const FlatSection({
    super.key,
    required this.children,
    this.showDividers = true,
    this.dividerIndent = 16,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: context.colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (showDividers && i < children.length - 1)
              FlatHairlineDivider(indent: dividerIndent),
          ],
        ],
      ),
    );
  }
}
