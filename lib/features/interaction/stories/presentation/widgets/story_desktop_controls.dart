import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Desktop keyboard shortcuts and flanking navigation paddles for the Story Viewer.
///
/// Mobile viewports (`< 680px`) render [child] untouched without extra paddles.
class StoryDesktopControls extends StatefulWidget {
  final Widget child;
  final bool hasPreviousAuthor;
  final bool hasNextAuthor;
  final VoidCallback onNextSegment;
  final VoidCallback onPreviousSegment;
  final VoidCallback onPreviousAuthor;
  final VoidCallback onNextAuthor;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onClose;

  const StoryDesktopControls({
    super.key,
    required this.child,
    required this.hasPreviousAuthor,
    required this.hasNextAuthor,
    required this.onNextSegment,
    required this.onPreviousSegment,
    required this.onPreviousAuthor,
    required this.onNextAuthor,
    required this.onTogglePlayPause,
    required this.onClose,
  });

  @override
  State<StoryDesktopControls> createState() => _StoryDesktopControlsState();
}

class _StoryDesktopControlsState extends State<StoryDesktopControls> {
  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 680;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowRight):
            widget.onNextSegment,
        const SingleActivator(LogicalKeyboardKey.arrowLeft):
            widget.onPreviousSegment,
        const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true):
            widget.onNextAuthor,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true):
            widget.onPreviousAuthor,
        const SingleActivator(LogicalKeyboardKey.pageDown): widget.onNextAuthor,
        const SingleActivator(LogicalKeyboardKey.pageUp):
            widget.onPreviousAuthor,
        const SingleActivator(LogicalKeyboardKey.space):
            widget.onTogglePlayPause,
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (isWide)
              Positioned(
                left: 20,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _DesktopPaddleButton(
                    icon: LucideIcons.chevronLeft,
                    tooltip: widget.hasPreviousAuthor
                        ? 'Previous story (Left Arrow)'
                        : 'Previous (Left Arrow)',
                    onTap: widget.onPreviousSegment,
                    onLongPress: widget.hasPreviousAuthor
                        ? widget.onPreviousAuthor
                        : null,
                  ),
                ),
              ),
            if (isWide)
              Positioned(
                right: 20,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _DesktopPaddleButton(
                    icon: LucideIcons.chevronRight,
                    tooltip: widget.hasNextAuthor
                        ? 'Next story (Right Arrow)'
                        : 'Next (Right Arrow)',
                    onTap: widget.onNextSegment,
                    onLongPress:
                        widget.hasNextAuthor ? widget.onNextAuthor : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DesktopPaddleButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _DesktopPaddleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.onLongPress,
  });

  @override
  State<_DesktopPaddleButton> createState() => _DesktopPaddleButtonState();
}

class _DesktopPaddleButtonState extends State<_DesktopPaddleButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: _hovered ? 0.68 : 0.42),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: _hovered ? 0.36 : 0.16),
              ),
            ),
            child: Icon(widget.icon, color: Colors.white, size: 24),
          ),
        ),
      ),
    );
  }
}
