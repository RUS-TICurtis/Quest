import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Modal bottom sheet for choosing the active Quest theme palette.
class ThemePaletteSheet extends StatelessWidget {
  static const List<String> themes = [
    'Midnight OLED',
    'Deep Cyber Dark',
    'Aurora Nebula',
    'Emerald Matrix',
  ];

  final String selectedTheme;
  final ValueChanged<String> onSelected;

  const ThemePaletteSheet({
    super.key,
    required this.selectedTheme,
    required this.onSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required String selectedTheme,
    required ValueChanged<String> onSelected,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ThemePaletteSheet(
        selectedTheme: selectedTheme,
        onSelected: onSelected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Select Theme Palette',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          ...themes.map(
            (t) => ListTile(
              title: Text(t, style: TextStyle(color: colors.textPrimary)),
              leading: Icon(
                LucideIcons.palette,
                color: t == selectedTheme ? colors.gold : colors.questBlue,
              ),
              trailing: t == selectedTheme
                  ? Icon(LucideIcons.circleCheck, color: colors.gold)
                  : null,
              onTap: () {
                HapticFeedback.lightImpact();
                onSelected(t);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: colors.card,
                    content: Text('Applied theme: $t'),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
