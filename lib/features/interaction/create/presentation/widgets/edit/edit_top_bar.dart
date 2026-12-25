import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// WhatsApp-style top chrome for [MediaEditPreviewScreen].
/// Provides tactile circular controls for discard, mute, trim (video),
/// crop (image), stickers, text overlay, drawing, and filters.
class EditTopBar extends StatelessWidget {
  final bool isVideo;
  final bool isMuted;
  final bool isCaptionActive;
  final bool isDrawingActive;
  final bool isFilterActive;
  final bool isTrimActive;
  final bool isHd;
  final bool isCompressing;
  final String? videoMetaBadge;
  final VoidCallback onDiscard;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleCaption;
  final VoidCallback onToggleDrawing;
  final VoidCallback onToggleFilters;
  final VoidCallback? onToggleCropping;
  final VoidCallback onToggleTrim;
  final VoidCallback? onToggleHd;
  final VoidCallback onOpenStickers;

  const EditTopBar({
    super.key,
    required this.isVideo,
    required this.isMuted,
    required this.isCaptionActive,
    required this.isDrawingActive,
    required this.isFilterActive,
    required this.isTrimActive,
    this.isHd = false,
    this.isCompressing = false,
    this.videoMetaBadge,
    required this.onDiscard,
    required this.onToggleMute,
    required this.onToggleCaption,
    required this.onToggleDrawing,
    required this.onToggleFilters,
    this.onToggleCropping,
    required this.onToggleTrim,
    this.onToggleHd,
    required this.onOpenStickers,
  });

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.questBlue;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Row(
            children: [
              _TopCircleAction(
                icon: LucideIcons.x,
                tooltip: 'Close',
                onTap: onDiscard,
              ),
              if (isVideo && videoMetaBadge != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.56),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isCompressing) ...[
                        const SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.6,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        videoMetaBadge!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              if (isVideo) ...[
                if (onToggleHd != null) ...[
                  _HdQualityPill(
                    isHd: isHd,
                    accentColor: accent,
                    onTap: onToggleHd!,
                  ),
                  const SizedBox(width: 6),
                ],
                _TopCircleAction(
                  icon: isMuted ? LucideIcons.volumeX : LucideIcons.volume2,
                  tooltip: isMuted ? 'Unmute' : 'Mute',
                  isActive: isMuted,
                  accentColor: accent,
                  onTap: onToggleMute,
                ),
                const SizedBox(width: 8),
                _TopCircleAction(
                  icon: LucideIcons.scissors,
                  tooltip: 'Trim',
                  isActive: isTrimActive,
                  accentColor: accent,
                  onTap: onToggleTrim,
                ),
                const SizedBox(width: 8),
              ] else if (onToggleCropping != null) ...[
                _TopCircleAction(
                  icon: LucideIcons.crop,
                  tooltip: 'Crop',
                  accentColor: accent,
                  onTap: onToggleCropping!,
                ),
                const SizedBox(width: 8),
              ],
              _TopCircleAction(
                icon: LucideIcons.smile,
                tooltip: 'Stickers',
                accentColor: accent,
                onTap: onOpenStickers,
              ),
              const SizedBox(width: 8),
              _TopCircleAction(
                icon: LucideIcons.type,
                tooltip: 'Text',
                isActive: isCaptionActive,
                accentColor: accent,
                onTap: onToggleCaption,
              ),
              const SizedBox(width: 8),
              _TopCircleAction(
                icon: LucideIcons.pencil,
                tooltip: 'Draw',
                isActive: isDrawingActive,
                accentColor: accent,
                onTap: onToggleDrawing,
              ),
              const SizedBox(width: 8),
              _TopCircleAction(
                icon: LucideIcons.sparkles,
                tooltip: 'Filters',
                isActive: isFilterActive,
                accentColor: accent,
                onTap: onToggleFilters,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopCircleAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final Color? accentColor;
  final VoidCallback onTap;

  const _TopCircleAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isActive = false,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isActive
        ? (accentColor ?? Colors.white)
        : Colors.black.withValues(alpha: 0.48);

    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: isActive ? 0.55 : 0.2),
              width: 1,
            ),
          ),
          child: Icon(icon, color: Colors.white, size: 19),
        ),
      ),
    );
  }
}

class _HdQualityPill extends StatelessWidget {
  final bool isHd;
  final Color accentColor;
  final VoidCallback onTap;

  const _HdQualityPill({
    required this.isHd,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isHd ? 'HD quality' : 'Standard quality',
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: isHd ? accentColor : Colors.black.withValues(alpha: 0.48),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withValues(alpha: isHd ? 0.75 : 0.35),
              width: 1.2,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            'HD',
            style: TextStyle(
              color: isHd ? Colors.white : Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ),
    );
  }
}
