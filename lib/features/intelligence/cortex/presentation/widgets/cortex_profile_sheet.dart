import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/intelligence/cortex/data/cortex_preferences_provider.dart';

/// Per-user Cortex AI Profile & Capabilities sheet (coaching style, emoji
/// moderation, and custom capabilities).
class CortexProfileSheet extends ConsumerStatefulWidget {
  const CortexProfileSheet({super.key});

  static Future<void> show(BuildContext context) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const CortexProfileSheet(),
    );
  }

  @override
  ConsumerState<CortexProfileSheet> createState() => _CortexProfileSheetState();
}

class _CortexProfileSheetState extends ConsumerState<CortexProfileSheet> {
  final TextEditingController _capController = TextEditingController();

  @override
  void dispose() {
    _capController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final prefs = ref.watch(cortexPreferencesProvider);
    final notifier = ref.read(cortexPreferencesProvider.notifier);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          border: Border(top: BorderSide(color: colors.border)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: colors.textMuted.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(LucideIcons.sparkles,
                          color: colors.questBlue, size: 19),
                      const SizedBox(width: 8),
                      Text(
                        'Cortex Profile',
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Coaching Style',
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: CortexCoachingStyle.values.map((style) {
                      final selected = prefs.coachingStyle == style;
                      return ChoiceChip(
                        label: Text(style.label),
                        selected: selected,
                        selectedColor: colors.questBlue,
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : colors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          notifier.setCoachingStyle(style);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Emoji Usage',
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: CortexEmojiLevel.values.map((level) {
                      final selected = prefs.emojiLevel == level;
                      return ChoiceChip(
                        label: Text(level.label),
                        selected: selected,
                        selectedColor: colors.questBlue,
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : colors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          notifier.setEmojiLevel(level);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Capabilities',
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...prefs.capabilities.map((cap) {
                    return SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        cap.label,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 13.5,
                        ),
                      ),
                      value: cap.enabled,
                      activeThumbColor: colors.questBlue,
                      onChanged: (_) => notifier.toggleCapability(cap.id),
                    );
                  }),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          textCapitalization: TextCapitalization.sentences,
                          controller: _capController,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13.5,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Add custom capability...',
                            hintStyle: TextStyle(
                              color: colors.textMuted,
                              fontSize: 13,
                            ),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: colors.questBlue,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(LucideIcons.plus, size: 18),
                        onPressed: () {
                          notifier.addCustomCapability(_capController.text);
                          _capController.clear();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
