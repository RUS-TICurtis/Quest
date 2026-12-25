import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Clean bottom action bar for [MediaEditPreviewScreen].
/// Caption entry and quick-story publishing live in [ShareExperienceScreen]
/// so the edit canvas stays unobstructed.
class EditBottomBar extends StatelessWidget {
  final VoidCallback onNext;
  final bool isExporting;

  const EditBottomBar({
    super.key,
    required this.onNext,
    this.isExporting = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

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
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.questBlue,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  elevation: 6,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 13,
                  ),
                  shadowColor: colors.questBlue.withValues(alpha: 0.45),
                ),
                onPressed: isExporting
                    ? null
                    : () {
                        HapticFeedback.mediumImpact();
                        onNext();
                      },
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Next',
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
