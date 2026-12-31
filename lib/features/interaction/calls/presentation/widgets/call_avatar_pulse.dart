import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors.dart';

/// Peer call avatar with gentle concentric halo rings that pulse while ringing
/// or reacting to active peer speech (respects reduced motion preferences).
class CallAvatarPulse extends StatefulWidget {
  final String displayName;
  final String? avatarUrl;
  final bool isPulsing;
  final Color haloColor;
  final double radius;

  const CallAvatarPulse({
    super.key,
    required this.displayName,
    this.avatarUrl,
    required this.isPulsing,
    this.haloColor = AppColors.emerald,
    this.radius = 56,
  });

  @override
  State<CallAvatarPulse> createState() => _CallAvatarPulseState();
}

class _CallAvatarPulseState extends State<CallAvatarPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    if (widget.isPulsing) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant CallAvatarPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPulsing && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isPulsing && _controller.isAnimating) {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final hasAvatar =
        widget.avatarUrl != null && widget.avatarUrl!.trim().isNotEmpty;
    final initial = widget.displayName.trim().isNotEmpty
        ? widget.displayName.trim()[0].toUpperCase()
        : 'Q';
    final outerSize = widget.radius * 2 + 52;

    return SizedBox(
      width: outerSize,
      height: outerSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.isPulsing && !reducedMotion)
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = _controller.value;
                final scale = 1.0 + (t * 0.42);
                final opacity = (1.0 - t).clamp(0.0, 1.0) * 0.36;
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: widget.radius * 2,
                    height: widget.radius * 2,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.haloColor.withValues(alpha: opacity),
                        width: 2.2,
                      ),
                    ),
                  ),
                );
              },
            ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: widget.isPulsing
                    ? widget.haloColor.withValues(alpha: 0.72)
                    : Colors.white.withValues(alpha: 0.22),
                width: 2.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: widget.haloColor.withValues(
                    alpha: widget.isPulsing ? 0.34 : 0.10,
                  ),
                  blurRadius: widget.isPulsing ? 28 : 14,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: CircleAvatar(
              radius: widget.radius,
              backgroundColor: const Color(0xFF1E293B),
              backgroundImage: hasAvatar ? NetworkImage(widget.avatarUrl!) : null,
              child: !hasAvatar
                  ? Text(
                      initial,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: widget.radius * 0.62,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}
