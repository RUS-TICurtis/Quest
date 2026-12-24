import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/emoji/emoji_style_provider.dart';
import 'package:quest/core/emoji/emoji_style_resolver.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Compact style-pack switcher button for the Emoji Picker header.
class EmojiStyleMenuButton extends ConsumerWidget {
  const EmojiStyleMenuButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activePack = ref.watch(emojiStyleProvider);
    final colors = context.colors;

    return PopupMenuButton<EmojiStylePack>(
      tooltip: 'Emoji style',
      icon: Icon(
        LucideIcons.slidersHorizontal,
        size: 18,
        color: colors.textSecondary,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      color: colors.surface,
      onSelected: (pack) {
        HapticFeedback.selectionClick();
        ref.read(emojiStyleProvider.notifier).setStyle(pack);
      },
      itemBuilder: (_) => EmojiStylePack.values.map((pack) {
        final isSelected = pack == activePack;
        return PopupMenuItem<EmojiStylePack>(
          value: pack,
          child: Row(
            children: [
              Icon(
                isSelected ? LucideIcons.circleDot : LucideIcons.circle,
                size: 16,
                color: isSelected ? colors.questBlue : colors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  pack.label,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14,
                    fontWeight:
                        isSelected ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
