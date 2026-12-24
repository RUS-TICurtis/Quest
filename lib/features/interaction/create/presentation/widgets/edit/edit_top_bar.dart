import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class EditTopBar extends StatelessWidget {
  final bool isVideo;
  final bool isMuted;
  final bool isCaptionActive;
  final bool isDrawingActive;
  final bool isFilterActive;
  final VoidCallback onDiscard;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleCaption;
  final VoidCallback onToggleDrawing;
  final VoidCallback onToggleFilters;
  final VoidCallback onOpenStickers;

  const EditTopBar({
    super.key,
    required this.isVideo,
    required this.isMuted,
    required this.isCaptionActive,
    this.isDrawingActive = false,
    this.isFilterActive = false,
    required this.onDiscard,
    required this.onToggleMute,
    required this.onToggleCaption,
    required this.onToggleDrawing,
    required this.onToggleFilters,
    required this.onOpenStickers,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            // Close / Discard Button
            _TopCircleButton(
              icon: LucideIcons.x,
              tooltip: 'Discard',
              onPressed: onDiscard,
            ),
            const Spacer(),

            // Video Audio Mute Toggle (video only)
            if (isVideo) ...[
              _TopCircleButton(
                icon: isMuted ? LucideIcons.volumeX : LucideIcons.volume2,
                tooltip: isMuted ? 'Unmute' : 'Mute',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onToggleMute();
                },
              ),
              const SizedBox(width: 12),
            ],

            // Text / Caption Overlay Tool
            _TopCircleButton(
              icon: LucideIcons.type,
              tooltip: 'Add Text',
              isActive: isCaptionActive,
              onPressed: () {
                HapticFeedback.lightImpact();
                onToggleCaption();
              },
            ),
            const SizedBox(width: 10),

            // Freehand Drawing / Pencil Tool
            _TopCircleButton(
              icon: LucideIcons.pencil,
              tooltip: 'Draw',
              isActive: isDrawingActive,
              onPressed: () {
                HapticFeedback.lightImpact();
                onToggleDrawing();
              },
            ),
            const SizedBox(width: 10),

            // Color Filters Tool
            _TopCircleButton(
              icon: LucideIcons.sparkles,
              tooltip: 'Filters',
              isActive: isFilterActive,
              onPressed: () {
                HapticFeedback.lightImpact();
                onToggleFilters();
              },
            ),
            const SizedBox(width: 10),

            // Searchable Emoji / Sticker Drawer
            _TopCircleButton(
              icon: LucideIcons.smile,
              tooltip: 'Stickers & Emojis',
              onPressed: () {
                HapticFeedback.lightImpact();
                onOpenStickers();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TopCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final VoidCallback onPressed;

  const _TopCircleButton({
    required this.icon,
    required this.tooltip,
    this.isActive = false,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: isActive ? Colors.white : Colors.black45,
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white24,
          width: 1,
        ),
      ),
      child: IconButton(
        icon: Icon(
          icon,
          size: 20,
          color: isActive ? Colors.black : Colors.white,
        ),
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}
