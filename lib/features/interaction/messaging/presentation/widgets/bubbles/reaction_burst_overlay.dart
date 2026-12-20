import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Pure-Flutter radiating emoji particle burst triggered when a user reacts
/// to a chat message. Self-removes once the animation completes.
class ReactionBurstOverlay {
  ReactionBurstOverlay._();

  static void show(
    BuildContext context, {
    required String emoji,
    Offset? globalPosition,
  }) {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    final size = MediaQuery.of(context).size;
    final origin = globalPosition ?? Offset(size.width * 0.5, size.height * 0.55);

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ReactionBurstLayer(
        emoji: emoji,
        origin: origin,
        onComplete: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }
}

class _ReactionBurstLayer extends StatefulWidget {
  final String emoji;
  final Offset origin;
  final VoidCallback onComplete;

  const _ReactionBurstLayer({
    required this.emoji,
    required this.origin,
    required this.onComplete,
  });

  @override
  State<_ReactionBurstLayer> createState() => _ReactionBurstLayerState();
}

class _ReactionBurstLayerState extends State<_ReactionBurstLayer>
    with SingleTickerProviderStateMixin {
  static const int _particleCount = 10;
  late final AnimationController _controller;
  late final List<_BurstParticle> _particles;

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    _particles = List.generate(_particleCount, (i) {
      final angle = (i / _particleCount) * 2 * math.pi +
          (rng.nextDouble() - 0.5) * 0.45;
      final distance = 48.0 + rng.nextDouble() * 52.0;
      return _BurstParticle(
        dx: math.cos(angle) * distance,
        dy: math.sin(angle) * distance - 24.0,
        size: 16.0 + rng.nextDouble() * 10.0,
        rotation: (rng.nextDouble() - 0.5) * 0.9,
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    )
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onComplete();
        }
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final eased = Curves.easeOutCubic.transform(t);
          final opacity = (1.0 - math.pow(t, 1.8)).clamp(0.0, 1.0).toDouble();
          return Stack(
            children: _particles.map((p) {
              return Positioned(
                left: widget.origin.dx + p.dx * eased - p.size / 2,
                top: widget.origin.dy + p.dy * eased - p.size / 2,
                child: Opacity(
                  opacity: opacity,
                  child: Transform.rotate(
                    angle: p.rotation * eased,
                    child: Transform.scale(
                      scale: 0.7 + 0.5 * (1.0 - t),
                      child: Text(
                        widget.emoji,
                        style: TextStyle(fontSize: p.size),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

class _BurstParticle {
  final double dx;
  final double dy;
  final double size;
  final double rotation;

  const _BurstParticle({
    required this.dx,
    required this.dy,
    required this.size,
    required this.rotation,
  });
}
