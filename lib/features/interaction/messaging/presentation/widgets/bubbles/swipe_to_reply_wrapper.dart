import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Wraps a chat message bubble with a smooth WhatsApp-style right-swipe-to-reply
/// gesture that excludes the `24dp` system edge zones (preventing collisions
/// with Android's left/right system back-swipe) and passes through cleanly on
/// desktop viewports (`>= 768px`) so mouse text selection stays unobstructed.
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
  static const double _triggerThreshold = 56.0;
  static const double _maxDrag = 80.0;
  static const double _systemEdgeInset = 24.0;

  double _dragOffset = 0.0;
  double _resetStart = 0.0;
  bool _triggered = false;
  bool _ignoreDrag = false;

  late final AnimationController _resetController;
  late final Animation<double> _resetCurve;

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(_onResetTick);
    _resetCurve = CurvedAnimation(
      parent: _resetController,
      curve: Curves.easeOutCubic,
    );
  }

  void _onResetTick() {
    if (!mounted) return;
    setState(() => _dragOffset = _resetStart * (1.0 - _resetCurve.value));
  }

  @override
  void dispose() {
    _resetController.removeListener(_onResetTick);
    _resetController.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final x = details.globalPosition.dx;
    // Never hijack Android's left/right edge back-swipe zones.
    if (x < _systemEdgeInset || x > screenWidth - _systemEdgeInset) {
      _ignoreDrag = true;
      return;
    }
    _ignoreDrag = false;
    if (_resetController.isAnimating) {
      _resetController.stop();
    }
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled || _ignoreDrag) return;
    final next = (_dragOffset + details.delta.dx).clamp(0.0, _maxDrag);
    if (next == _dragOffset) return;
    setState(() => _dragOffset = next);

    if (!_triggered && _dragOffset >= _triggerThreshold) {
      _triggered = true;
      HapticFeedback.lightImpact();
    } else if (_triggered && _dragOffset < _triggerThreshold) {
      _triggered = false;
    }
  }

  void _onDragEnd(DragEndDetails details) {
    if (!widget.enabled || _ignoreDrag) {
      _ignoreDrag = false;
      return;
    }
    if (_triggered) {
      widget.onReply();
    }
    _triggered = false;

    if (_dragOffset == 0.0) return;
    _resetStart = _dragOffset;
    _resetController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    if (!widget.enabled || isDesktop) return widget.child;

    final progress = (_dragOffset / _triggerThreshold).clamp(0.0, 1.0);
    final colors = context.colors;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: () => _onDragEnd(DragEndDetails()),
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dragOffset > 4)
            Positioned(
              left: 12,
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
