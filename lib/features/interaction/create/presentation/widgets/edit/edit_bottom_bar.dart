import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// WhatsApp-style bottom metadata caption bar + "Send To" button for
/// [MediaEditPreviewScreen]. Kept outside the photo burn-in [RepaintBoundary]
/// so bottom captions stay searchable/editable metadata in Stories & Feed.
///
/// Features:
/// - Semi-transparent dark gradient scrim (`Colors.transparent` -> `Colors.black87`)
/// - Auto-expands smoothly from 1 to 5 visible lines before scrolling
/// - 1,024-character cap with subtle remaining-character badge when <= 100 left
/// - Pairs with `InlineMarkdownEditingController` for live `*bold*` / `_italic_`
class EditBottomBar extends StatefulWidget {
  final TextEditingController captionController;
  final VoidCallback onNext;
  final VoidCallback? onQuickStory;

  static const int maxCaptionLength = 1024;
  static const int counterThreshold = 924;

  const EditBottomBar({
    super.key,
    required this.captionController,
    required this.onNext,
    this.onQuickStory,
  });

  @override
  State<EditBottomBar> createState() => _EditBottomBarState();
}

class _EditBottomBarState extends State<EditBottomBar> {
  @override
  void initState() {
    super.initState();
    widget.captionController.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant EditBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.captionController != widget.captionController) {
      oldWidget.captionController.removeListener(_onTextChanged);
      widget.captionController.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.captionController.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;
    final charCount = widget.captionController.text.length;
    final remaining = EditBottomBar.maxCaptionLength - charCount;
    final showCounter = charCount >= EditBottomBar.counterThreshold;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black87],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 18, 14, keyboardInset + 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Metadata caption pill (1 -> 5 lines, 1,024 char limit)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F2C34).withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: widget.captionController,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: EditBottomBar.maxCaptionLength,
                          maxLengthEnforcement: MaxLengthEnforcement.enforced,
                          textCapitalization: TextCapitalization.sentences,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            height: 1.32,
                          ),
                          cursorColor: colors.questBlue,
                          decoration: const InputDecoration(
                            hintText: 'Add a caption…',
                            hintStyle: TextStyle(
                              color: Colors.white60,
                              fontSize: 14.5,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            counterText: '',
                            contentPadding: EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                      if (showCounter)
                        Padding(
                          padding: const EdgeInsets.only(left: 6, bottom: 10),
                          child: Text(
                            '$remaining',
                            style: TextStyle(
                              color: remaining <= 20
                                  ? Colors.redAccent
                                  : Colors.white60,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (widget.onQuickStory != null) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: 'Add to My Story',
                  child: Material(
                    color: const Color(0xFF1F2C34).withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(24),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        FocusScope.of(context).unfocus();
                        widget.onQuickStory!();
                      },
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                            width: 1,
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.circlePlus,
                              color: Colors.white,
                              size: 18,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Story',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),

              // "Send To" / Next Pill
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.questBlue,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  elevation: 6,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 13,
                  ),
                  shadowColor: colors.questBlue.withValues(alpha: 0.5),
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  FocusScope.of(context).unfocus();
                  widget.onNext();
                },
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Send To',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                    SizedBox(width: 6),
                    Icon(LucideIcons.arrowRight, size: 18),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
