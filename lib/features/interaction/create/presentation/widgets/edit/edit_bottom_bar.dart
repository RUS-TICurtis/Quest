import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// WhatsApp-style optional bottom caption input + "Send To" button for
/// [MediaEditPreviewScreen]. Kept outside the photo burn-in [RepaintBoundary]
/// so bottom captions stay editable metadata in Stories & Feed.
class EditBottomBar extends StatelessWidget {
  final TextEditingController captionController;
  final VoidCallback onNext;

  const EditBottomBar({
    super.key,
    required this.captionController,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 8, 14, keyboardInset + 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Optional bottom caption pill
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                    width: 1,
                  ),
                ),
                child: TextField(
                  controller: captionController,
                  minLines: 1,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    height: 1.3,
                  ),
                  cursorColor: colors.questBlue,
                  decoration: const InputDecoration(
                    hintText: 'Add a caption…',
                    hintStyle: TextStyle(color: Colors.white60, fontSize: 14.5),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // "Send To" / Next Pill
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.questBlue,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                elevation: 6,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                shadowColor: colors.questBlue.withValues(alpha: 0.5),
              ),
              onPressed: () {
                HapticFeedback.mediumImpact();
                FocusScope.of(context).unfocus();
                onNext();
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
    );
  }
}
