import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Wraps a chat message bubble with a smooth left-swipe-to-reply gesture.
/// Fires [onReply] once the drag passes [_triggerThreshold] and snaps back.
class SwipeToReplyWrapper extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply;
  final bool enabled;

  const SwipeToReplyWrapper({
    super.key,
    required this.child,
    required this.onReply,
    this.enabled = true,
  });

  @override
  State<SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<SwipeToReplyWrapper>
    with SingleTickerProviderStateMixin {
  static const double _triggerThreshold = 58.0;
  static const double _maxDrag = 84.0;

  double _dragOffset = 0.0;
  bool _triggered = false;

  late final AnimationController _resetController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  Animation<double>? _resetAnimation;

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    final next = (_dragOffset + details.delta.dx).clamp(-_maxDrag, 0.0);
    if (next == _dragOffset) return;
    setState(() => _dragOffset = next);

    if (!_triggered && _dragOffset <= -_triggerThreshold) {
      _triggered = true;
      HapticFeedback.lightImpact();
    } else if (_triggered && _dragOffset > -_triggerThreshold) {
      _triggered = false;
    }
  }

  void _onDragEnd(DragEndDetails details) {
    if (!widget.enabled) return;
    if (_triggered) {
      widget.onReply();
    }
    _triggered = false;

    final start = _dragOffset;
    if (start == 0.0) return;

    _resetController.stop();
    _resetAnimation = Tween<double>(begin: start, end: 0.0).animate(
      CurvedAnimation(parent: _resetController, curve: Curves.easeOutCubic),
    )..addListener(() {
        if (mounted) setState(() => _dragOffset = _resetAnimation!.value);
      });
    _resetController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final progress = (-_dragOffset / _triggerThreshold).clamp(0.0, 1.0);
    final colors = context.colors;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: () => _onDragEnd(DragEndDetails()),
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          if (_dragOffset < -4)
            Positioned(
              right: 12,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.7 + (0.3 * progress),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: colors.surface.withValues(alpha: 0.9),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.reply,
                      size: 16,
                      color: _triggered ? colors.questBlue : colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
