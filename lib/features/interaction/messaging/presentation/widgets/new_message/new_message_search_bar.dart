import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class NewMessageSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const NewMessageSearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasText = controller.text.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: colors.border.withValues(alpha: 0.6),
          ),
        ),
        child: TextField(
          textCapitalization: TextCapitalization.sentences,
          controller: controller,
          style: TextStyle(color: colors.textPrimary, fontSize: 14.5),
          cursorColor: colors.questBlue,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: 'Search Contacts',
            hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
            prefixIcon: Icon(
              LucideIcons.search,
              color: colors.textMuted,
              size: 20,
            ),
            suffixIcon: hasText
                ? IconButton(
                    tooltip: 'Close',
                    icon: Icon(LucideIcons.x, size: 18, color: colors.textMuted),
                    onPressed: onClear,
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
    );
  }
}
