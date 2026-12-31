import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/game_session_header_bar.dart';

class _Stroke {
  final Color color;
  final List<Offset> points;
  _Stroke(this.color, this.points);
}

/// Pure-Flutter Quick Draw / Pictionary sketch canvas mini-game.
class QuickDrawScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String? peerName;
  final bool isSpectator;

  const QuickDrawScreen({
    super.key,
    this.onlineSessionId,
    this.peerName,
    this.isSpectator = false,
  });

  @override
  ConsumerState<QuickDrawScreen> createState() => _QuickDrawScreenState();
}

class _QuickDrawScreenState extends ConsumerState<QuickDrawScreen> {
  static const _prompts = [
    'Owl', 'Campfire', 'Headphones', 'Coffee Cup', 'Mountain',
    'Bicycle', 'Rocket', 'Guitar', 'Pizza Slice', 'Sneaker',
  ];
  static const _palette = [
    Colors.white,
    Color(0xFF2563EB),
    Color(0xFFEC4899),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
  ];

  final List<_Stroke> _strokes = [];
  Color _selectedColor = Colors.white;
  String _prompt = _prompts.first;

  void _shufflePrompt() {
    HapticFeedback.selectionClick();
    setState(() {
      _prompt = _prompts[Random().nextInt(_prompts.length)];
      _strokes.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        title: const Text('Quick Draw', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Undo',
            icon: const Icon(LucideIcons.undo2, size: 20),
            onPressed: _strokes.isEmpty
                ? null
                : () => setState(() => _strokes.removeLast()),
          ),
          IconButton(
            tooltip: 'Clear',
            icon: const Icon(LucideIcons.trash2, size: 20),
            onPressed: _strokes.isEmpty
                ? null
                : () => setState(() => _strokes.clear()),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              GameSessionHeaderBar(
                sessionId: widget.onlineSessionId,
                gameTitle: 'Quick Draw',
                gameSlug: 'quick-draw',
                peerName: widget.peerName,
                isSpectator: widget.isSpectator,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Draw: $_prompt',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _shufflePrompt,
                    icon: const Icon(LucideIcons.shuffle, size: 16),
                    label: const Text('New word'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    color: const Color(0xFF0B1120),
                    child: GestureDetector(
                      onPanStart: (d) => setState(
                        () => _strokes.add(
                          _Stroke(_selectedColor, [d.localPosition]),
                        ),
                      ),
                      onPanUpdate: (d) => setState(() {
                        if (_strokes.isNotEmpty) {
                          _strokes.last.points.add(d.localPosition);
                        }
                      }),
                      child: CustomPaint(
                        painter: _CanvasPainter(_strokes),
                        size: Size.infinite,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _palette.map((c) {
                  final active = c == _selectedColor;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedColor = c),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active ? colors.questBlue : colors.border,
                          width: active ? 3 : 1,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CanvasPainter extends CustomPainter {
  final List<_Stroke> strokes;
  _CanvasPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      for (var i = 0; i < s.points.length - 1; i++) {
        canvas.drawLine(s.points[i], s.points[i + 1], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter oldDelegate) => true;
}
