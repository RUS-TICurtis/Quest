import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';

/// Post-call quality rating modal (1–5 stars + Telegram-style problem tags).
class CallRatingSheet extends ConsumerStatefulWidget {
  final bool isVideoCall;

  const CallRatingSheet({super.key, required this.isVideoCall});

  static Future<void> show(
    BuildContext context, {
    required bool isVideoCall,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CallRatingSheet(isVideoCall: isVideoCall),
    );
  }

  @override
  ConsumerState<CallRatingSheet> createState() => _CallRatingSheetState();
}

class _CallRatingSheetState extends ConsumerState<CallRatingSheet> {
  int _rating = 0;
  final Set<String> _selectedTags = {};
  final TextEditingController _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating < 1 || _rating > 5) return;
    HapticFeedback.mediumImpact();
    try {
      await ref.read(callControllerProvider.notifier).submitPostCallRating(
            rating: _rating,
            problemTags: _selectedTags.toList(),
            comment: _commentController.text.trim().isEmpty
                ? null
                : _commentController.text.trim(),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not submit rating: $e')),
        );
      }
    }
  }

  Future<void> _skip() async {
    HapticFeedback.lightImpact();
    await ref.read(callControllerProvider.notifier).dismissPostCallSummary();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final state = ref.watch(callControllerProvider);
    final tags = CallRatingProblemTag.allTags.where((tag) {
      if (!widget.isVideoCall &&
          (tag == CallRatingProblemTag.distortedVideo ||
              tag == CallRatingProblemTag.pixelatedVideo)) {
        return false;
      }
      return true;
    }).toList();

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.textMuted.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Rate Call Quality',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Your feedback helps improve call reliability.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (idx) {
                  final star = idx + 1;
                  final active = star <= _rating;
                  return IconButton(
                    iconSize: 32,
                    onPressed: state.isSubmittingRating
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            setState(() => _rating = star);
                          },
                    icon: Icon(
                      LucideIcons.star,
                      color: active ? colors.gold : colors.textMuted,
                    ),
                  );
                }),
              ),
              if (_rating > 0) ...[
                const SizedBox(height: 12),
                Text(
                  'Any issues? (optional)',
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: tags.map((tag) {
                    final selected = _selectedTags.contains(tag);
                    return FilterChip(
                      selected: selected,
                      label: Text(
                        CallRatingProblemTag.labelFor(tag),
                        style: TextStyle(
                          color: selected ? Colors.white : colors.textPrimary,
                          fontSize: 12,
                        ),
                      ),
                      selectedColor: colors.questBlue,
                      backgroundColor: colors.card,
                      side: BorderSide(
                        color: selected ? colors.questBlue : colors.border,
                      ),
                      onSelected: state.isSubmittingRating
                          ? null
                          : (val) {
                              HapticFeedback.selectionClick();
                              setState(() {
                                if (val) {
                                  _selectedTags.add(tag);
                                } else {
                                  _selectedTags.remove(tag);
                                }
                              });
                            },
                    );
                  }).toList(),
                ),
                if (_rating < 5) ...[
                  const SizedBox(height: 14),
                  TextField(
                    textCapitalization: TextCapitalization.sentences,
                    controller: _commentController,
                    maxLines: 2,
                    style: TextStyle(color: colors.textPrimary, fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: 'Add a quick note (optional)...',
                      hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
                      filled: true,
                      fillColor: colors.card,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.border),
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: state.isSubmittingRating ? null : _skip,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.textSecondary,
                        side: BorderSide(color: colors.border),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Skip'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed:
                          (_rating == 0 || state.isSubmittingRating) ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.questBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: state.isSubmittingRating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Submit',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
