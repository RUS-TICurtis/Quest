import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Telegram-style left-swipe gesture wrapper (> 48dp threshold) with a scaling
/// reply icon, medium haptic trigger, and spring snap-back.
class ChatV2SwipeWrapper extends StatefulWidget {
  final Widget child;
  final VoidCallback onReplyTriggered;
  final bool enabled;

  const ChatV2SwipeWrapper({
    super.key,
    required this.child,
    required this.onReplyTriggered,
    this.enabled = true,
  });

  @override
  State<ChatV2SwipeWrapper> createState() => _ChatV2SwipeWrapperState();
}

class _ChatV2SwipeWrapperState extends State<ChatV2SwipeWrapper>
    with SingleTickerProviderStateMixin {
  static const double _triggerThreshold = 48.0;
  static const double _maxDrag = 68.0;

  late final AnimationController _snapController;
  double _dragOffset = 0.0;
  double _snapStart = 0.0;
  bool _triggered = false;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        final t = Curves.easeOutBack.transform(_snapController.value);
        setState(() {
          _dragOffset = _snapStart * (1.0 - t);
        });
      });
  }

  @override
  void dispose() {
    _snapController.dispose();
    super.dispose();
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    _snapController.stop();
    // Telegram-style left swipe (negative delta)
    final next = (_dragOffset + details.delta.dx).clamp(-_maxDrag, 0.0);
    if (!_triggered && next.abs() >= _triggerThreshold) {
      _triggered = true;
      HapticFeedback.mediumImpact();
    } else if (_triggered && next.abs() < _triggerThreshold * 0.75) {
      _triggered = false;
    }
    setState(() => _dragOffset = next);
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!widget.enabled) return;
    final shouldTrigger = _triggered;
    _triggered = false;
    _snapStart = _dragOffset;
    _snapController.forward(from: 0.0);
    if (shouldTrigger) {
      widget.onReplyTriggered();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final progress = (_dragOffset.abs() / _triggerThreshold).clamp(0.0, 1.0);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onHorizontalDragCancel: () {
        _triggered = false;
        _snapStart = _dragOffset;
        _snapController.forward(from: 0.0);
      },
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          if (progress > 0.05)
            Positioned(
              right: 12,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.65 + (0.45 * progress),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: colors.questBlue.withValues(
                        alpha: progress >= 1.0 ? 0.22 : 0.12,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.reply,
                      size: 17,
                      color: colors.questBlue,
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
