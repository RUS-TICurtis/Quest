import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/widgets/media_overlay_content.dart';
import 'package:quest/features/interaction/create/presentation/widgets/edit/vertical_hue_slider.dart';

/// WhatsApp-style full-screen floating text overlay editor (`T` tool):
/// - Top toolbar: `[Done]`, `[Alignment Toggle]`, `[Background Style Toggle]`,
///   and `[Font Cycle Pill]`.
/// - Right edge: continuous [VerticalHueSlider] (white -> rainbow -> black)
///   with automatic black/white foreground contrast (`computeLuminance > 0.65`).
class EditCaptionOverlay extends StatefulWidget {
  final String caption;
  final Color backgroundColor;
  final CaptionStyleMode styleMode;
  final CaptionFontStyle fontStyle;
  final TextAlign textAlign;
  final ValueChanged<String> onCaptionChanged;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<CaptionStyleMode> onStyleChanged;
  final ValueChanged<CaptionFontStyle> onFontChanged;
  final ValueChanged<TextAlign> onAlignChanged;
  final VoidCallback onDismiss;

  const EditCaptionOverlay({
    super.key,
    required this.caption,
    required this.backgroundColor,
    required this.styleMode,
    required this.fontStyle,
    required this.textAlign,
    required this.onCaptionChanged,
    required this.onColorChanged,
    required this.onStyleChanged,
    required this.onFontChanged,
    required this.onAlignChanged,
    required this.onDismiss,
  });

  @override
  State<EditCaptionOverlay> createState() => _EditCaptionOverlayState();
}

class _EditCaptionOverlayState extends State<EditCaptionOverlay> {
  late TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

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

  TextAlign _nextAlign(TextAlign current) {
    switch (current) {
      case TextAlign.center:
        return TextAlign.left;
      case TextAlign.left:
        return TextAlign.right;
      case TextAlign.right:
      default:
        return TextAlign.center;
    }
  }

  IconData _alignIcon(TextAlign align) {
    switch (align) {
      case TextAlign.left:
        return LucideIcons.alignLeft;
      case TextAlign.right:
        return LucideIcons.alignRight;
      case TextAlign.center:
      default:
        return LucideIcons.alignCenter;
    }
  }

  BoxDecoration? _editorDecoration() {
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
          color: widget.backgroundColor.withValues(alpha: 0.62),
          borderRadius: BorderRadius.circular(12),
        );
      case CaptionStyleMode.typewriter:
        return BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(6),
        );
      case CaptionStyleMode.outlineOnly:
      case CaptionStyleMode.neon:
        return null;
    }
  }

  TextStyle _editorTextStyle() {
    final c = widget.backgroundColor;
    TextStyle base;

    switch (widget.styleMode) {
      case CaptionStyleMode.classicBar:
        base = const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w500,
        );
      case CaptionStyleMode.solidPill:
      case CaptionStyleMode.translucentPill:
        base = TextStyle(
          color: MediaOverlayContent.contrastForegroundFor(c),
          fontSize: 20,
          fontWeight: FontWeight.w700,
        );
      case CaptionStyleMode.outlineOnly:
        base = TextStyle(
          color: c == Colors.black87 ? Colors.white : c,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          shadows: const [
            Shadow(offset: Offset(-1.5, -1.5), blurRadius: 4, color: Colors.black87),
            Shadow(offset: Offset(1.5, 1.5), blurRadius: 4, color: Colors.black87),
          ],
        );
      case CaptionStyleMode.typewriter:
        return CaptionFontStyle.typewriter.applyTo(
          TextStyle(
            color: c == Colors.black87 ? Colors.white : c,
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        );
      case CaptionStyleMode.neon:
        final glow = c == Colors.black87 ? AppColors.questBlue : c;
        base = TextStyle(
          color: Colors.white,
          fontSize: 23,
          fontWeight: FontWeight.w800,
          shadows: [
            Shadow(blurRadius: 8, color: glow),
            Shadow(blurRadius: 20, color: glow),
          ],
        );
    }

    return widget.fontStyle.applyTo(base);
  }

  @override
  Widget build(BuildContext context) {
    final isClassicBar = widget.styleMode == CaptionStyleMode.classicBar;
    final textStyle = _editorTextStyle();
    final hintColor = (textStyle.color ?? Colors.white).withValues(alpha: 0.55);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onDismiss,
      child: Container(
        color: Colors.black.withValues(alpha: 0.62),
        child: SafeArea(
          child: Stack(
            children: [
              // 1. Top Toolbar: [Done] | [Align] [Style] [Font]
              Positioned(
                top: 8,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        widget.onDismiss();
                      },
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const Spacer(),
                    // Alignment toggle
                    _ToolbarPillButton(
                      icon: _alignIcon(widget.textAlign),
                      tooltip: 'Text alignment',
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onAlignChanged(_nextAlign(widget.textAlign));
                      },
                    ),
                    const SizedBox(width: 8),
                    // Background style toggle
                    _ToolbarPillButton(
                      icon: LucideIcons.highlighter,
                      label: widget.styleMode.label,
                      tooltip: 'Cycle background style',
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onStyleChanged(widget.styleMode.next);
                      },
                    ),
                    const SizedBox(width: 8),
                    // Font family switcher
                    _ToolbarPillButton(
                      icon: LucideIcons.type,
                      label: widget.fontStyle.label,
                      tooltip: 'Cycle font',
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onFontChanged(widget.fontStyle.next);
                      },
                    ),
                  ],
                ),
              ),

              // 2. Centered Live Caption Input
              Center(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: isClassicBar ? 0 : 24,
                    right: isClassicBar ? 0 : 58,
                  ),
                  child: GestureDetector(
                    onTap: () {}, // Absorb tap so tapping text doesn't dismiss
                    child: Container(
                      width: isClassicBar ? double.infinity : null,
                      constraints: isClassicBar
                          ? null
                          : const BoxConstraints(maxWidth: 300),
                      padding: EdgeInsets.symmetric(
                        horizontal: isClassicBar ? 18 : 16,
                        vertical: 8,
                      ),
                      decoration: _editorDecoration(),
                      child: TextField(
                        textCapitalization: TextCapitalization.sentences,
                        controller: _controller,
                        focusNode: _focusNode,
                        textAlign: widget.textAlign,
                        style: textStyle,
                        maxLines: 5,
                        minLines: 1,
                        cursorColor: textStyle.color ?? Colors.white,
                        cursorWidth: 2.0,
                        cursorHeight: 22.0,
                        cursorRadius: const Radius.circular(1),
                        onChanged: widget.onCaptionChanged,
                        onSubmitted: (_) => widget.onDismiss(),
                        decoration: InputDecoration(
                          hintText: 'Type something…',
                          hintStyle: textStyle.copyWith(color: hintColor),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // 3. Right-Edge Vertical Hue Color Slider (only visible when keyboard is hidden)
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                Positioned(
                  right: 10,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: VerticalHueSlider(
                      selectedColor: widget.backgroundColor,
                      onColorChanged: widget.onColorChanged,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarPillButton extends StatelessWidget {
  final IconData icon;
  final String? label;
  final String tooltip;
  final VoidCallback onTap;

  const _ToolbarPillButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: label != null ? 12 : 10,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 16),
              if (label != null) ...[
                const SizedBox(width: 5),
                Text(
                  label!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
