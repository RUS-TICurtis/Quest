import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Top toolbar shown while freehand drawing mode is active in
/// [MediaEditPreviewScreen]: Done pill, color palette swatches, and Undo.
class EditDrawingTopBar extends StatelessWidget {
  final Color selectedColor;
  final bool canUndo;
  final ValueChanged<Color> onSelectColor;
  final VoidCallback onUndo;
  final VoidCallback onDone;

  static const List<Color> palette = [
    Colors.white,
    Colors.black,
    Color(0xFFEF4444),
    Color(0xFFF59E0B),
    Color(0xFF10B981),
    Color(0xFF3B82F6),
    Color(0xFFA855F7),
  ];

  const EditDrawingTopBar({
    super.key,
    required this.selectedColor,
    required this.canUndo,
    required this.onSelectColor,
    required this.onUndo,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Row(
          children: [
            TextButton(
              style: TextButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                onDone();
              },
              child: const Text(
                'Done',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: palette.map((color) {
                    final selected = selectedColor == color;
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onSelectColor(color);
                      },
                      child: Container(
                        width: 26,
                        height: 26,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? Colors.white : Colors.white38,
                            width: selected ? 3 : 1.5,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            if (canUndo)
              IconButton(
                tooltip: 'Undo',
                icon: const Icon(LucideIcons.undo2, color: Colors.white),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  onUndo();
                },
              ),
          ],
        ),
      ),
    );
  }
}
