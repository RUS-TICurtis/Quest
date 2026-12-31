import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Rounded Satin Glass prompt card for Truth or Dare with animated transitions,
/// crisp accent framing, inline direct-on-card editing, and round completion.
class TodPromptCard extends StatelessWidget {
  final bool isTruth;
  final String prompt;
  final bool roundCompleted;
  final bool isEditing;
  final bool isOnline;
  final bool isBroadcasting;
  final String? responseText;
  final TextEditingController? editController;
  final FocusNode? editFocusNode;
  final VoidCallback onCompleteRound;
  final VoidCallback? onReply;
  final VoidCallback? onRandomize;
  final VoidCallback? onToggleKind;
  final VoidCallback? onSubmitEdit;
  final VoidCallback? onCancelEdit;

  const TodPromptCard({
    super.key,
    required this.isTruth,
    required this.prompt,
    required this.roundCompleted,
    required this.onCompleteRound,
    this.isEditing = false,
    this.isOnline = false,
    this.isBroadcasting = false,
    this.responseText,
    this.editController,
    this.editFocusNode,
    this.onReply,
    this.onRandomize,
    this.onToggleKind,
    this.onSubmitEdit,
    this.onCancelEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = isTruth ? colors.questBlue : colors.crimson;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: accent.withValues(alpha: isEditing ? 0.65 : 0.35),
          width: isEditing ? 1.5 : 1.0,
        ),
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.08),
            colors.surface,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.center,
                child: GestureDetector(
                  onTap: isEditing ? onToggleKind : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isTruth ? 'TRUTH' : 'DARE',
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            fontSize: 11,
                            height: 1.1,
                          ),
                        ),
                        if (isEditing) ...[
                          const SizedBox(width: 4),
                          Icon(
                            LucideIcons.arrowLeftRight,
                            size: 11,
                            color: accent,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (!isEditing && onRandomize != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Random',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(LucideIcons.dices, size: 19, color: accent),
                    onPressed: isBroadcasting ? null : onRandomize,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          if (isEditing && editController != null)
            TextField(
              controller: editController,
              focusNode: editFocusNode,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textAlign: TextAlign.center,
              maxLines: 5,
              minLines: 2,
              maxLength: 280,
              readOnly: isBroadcasting,
              inputFormatters: [LengthLimitingTextInputFormatter(280)],
              onSubmitted: (_) => onSubmitEdit?.call(),
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
              decoration: InputDecoration(
                hintText: isTruth ? 'Type a truth...' : 'Type a dare...',
                hintStyle: TextStyle(
                  color: colors.textMuted,
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                ),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            )
          else
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.95, end: 1.0).animate(anim),
                  child: child,
                ),
              ),
              child: SelectableText(
                prompt,
                key: ValueKey('${isTruth}_$prompt'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
          if (!isEditing &&
              responseText != null &&
              responseText!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                responseText!.trim(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (isEditing)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: isBroadcasting ? null : onCancelEdit,
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(110, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: isBroadcasting ? null : onSubmitEdit,
                  icon: Icon(
                    isOnline ? LucideIcons.send : LucideIcons.check,
                    size: 16,
                  ),
                  label: Text(
                    isOnline ? 'Send' : 'Set',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isOnline && onReply != null) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.textPrimary,
                      side: BorderSide(color: colors.border),
                      minimumSize: const Size(100, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: isBroadcasting ? null : onReply,
                    icon: const Icon(LucideIcons.reply, size: 15),
                    label: const Text(
                      'Reply',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.45)),
                    minimumSize: const Size(120, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: roundCompleted ? null : onCompleteRound,
                  icon: Icon(
                    roundCompleted ? LucideIcons.check : LucideIcons.sparkles,
                    size: 16,
                  ),
                  label: Text(
                    roundCompleted ? 'Done' : 'Complete',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
