import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/theme/app_colors.dart';

class EditCaptionOverlay extends StatefulWidget {
  final String caption;
  final Color backgroundColor;
  final CaptionStyleMode styleMode;
  final ValueChanged<String> onCaptionChanged;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<CaptionStyleMode> onStyleChanged;
  final VoidCallback onDismiss;

  const EditCaptionOverlay({
    super.key,
    required this.caption,
    required this.backgroundColor,
    required this.styleMode,
    required this.onCaptionChanged,
    required this.onColorChanged,
    required this.onStyleChanged,
    required this.onDismiss,
  });

  @override
  State<EditCaptionOverlay> createState() => _EditCaptionOverlayState();
}

class _EditCaptionOverlayState extends State<EditCaptionOverlay> {
  late TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  static const List<Color> _palette = [
    Colors.white,
    Colors.black87,
    AppColors.questBlue,
    AppColors.emerald,
    AppColors.crimson,
    Color(0xFF8B5CF6),
    AppColors.gold,
  ];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.caption);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  BoxDecoration _previewDecoration() {
    switch (widget.styleMode) {
      case CaptionStyleMode.classicBar:
        return const BoxDecoration(color: Colors.black54);
      case CaptionStyleMode.solidPill:
        return BoxDecoration(
          color: widget.backgroundColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        );
      case CaptionStyleMode.translucentPill:
        return BoxDecoration(
          color: widget.backgroundColor.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(12),
        );
      case CaptionStyleMode.typewriter:
        return BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(6),
        );
      case CaptionStyleMode.outlineOnly:
      case CaptionStyleMode.neon:
        return const BoxDecoration(color: Colors.transparent);
    }
  }

  TextStyle _previewTextStyle() {
    final c = widget.backgroundColor;
    switch (widget.styleMode) {
      case CaptionStyleMode.classicBar:
        return const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w500,
        );
      case CaptionStyleMode.solidPill:
        return TextStyle(
          color: c.computeLuminance() > 0.55 ? Colors.black : Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        );
      case CaptionStyleMode.translucentPill:
        return TextStyle(
          color: c.computeLuminance() > 0.65 ? Colors.black87 : Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        );
      case CaptionStyleMode.outlineOnly:
        return TextStyle(
          color: c == Colors.black87 ? Colors.white : c,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          shadows: const [
            Shadow(offset: Offset(-1.5, -1.5), blurRadius: 4, color: Colors.black87),
            Shadow(offset: Offset(1.5, 1.5), blurRadius: 4, color: Colors.black87),
          ],
        );
      case CaptionStyleMode.typewriter:
        return TextStyle(
          color: c == Colors.black87 ? Colors.white : c,
          fontFamily: 'monospace',
          fontSize: 16.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
        );
      case CaptionStyleMode.neon:
        final glow = c == Colors.black87 ? AppColors.questBlue : c;
        return TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          shadows: [
            Shadow(blurRadius: 6, color: glow),
            Shadow(blurRadius: 16, color: glow),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = _previewTextStyle();
    final isClassicBar = widget.styleMode == CaptionStyleMode.classicBar;

    return Container(
      color: Colors.black54,
      padding: EdgeInsets.symmetric(horizontal: isClassicBar ? 0 : 20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Live Styled Text Input
            Container(
              width: isClassicBar ? double.infinity : null,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: _previewDecoration(),
              child: TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _controller,
                focusNode: _focusNode,
                textAlign: TextAlign.center,
                style: textStyle,
                maxLines: 3,
                minLines: 1,
                cursorColor: textStyle.color ?? Colors.white,
                onChanged: widget.onCaptionChanged,
                onSubmitted: (_) => widget.onDismiss(),
                decoration: InputDecoration(
                  hintText: 'Type a caption…',
                  hintStyle: textStyle.copyWith(
                    color: (textStyle.color ?? Colors.white)
                        .withValues(alpha: 0.6),
                  ),
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 18),

            // 6 Style Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: CaptionStyleMode.values.map((mode) {
                  final selected = widget.styleMode == mode;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(
                        mode.label,
                        style: TextStyle(
                          color: selected ? Colors.black : Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      selected: selected,
                      selectedColor: Colors.white,
                      backgroundColor: Colors.black54,
                      side: BorderSide(
                        color: selected ? Colors.white : Colors.white24,
                      ),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        widget.onStyleChanged(mode);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            // 7 Color Swatches (includes White)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: _palette.map((color) {
                final isSelected = widget.backgroundColor == color;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onColorChanged(color);
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected
                            ? (color == Colors.white
                                ? AppColors.questBlue
                                : Colors.white)
                            : Colors.white30,
                        width: isSelected ? 2.5 : 1,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 22),

            // Done Button
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              ),
              onPressed: widget.onDismiss,
              child: const Text(
                'Done',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
