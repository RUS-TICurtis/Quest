import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/chat_scroll_sync.dart';

/// Detent states for [ExpandableEmojiSheet].
enum EmojiSheetDetent { compact, expanded }

/// Telegram-style expandable emoji/sticker/GIF picker container with:
/// - **Compact Detent**: matches the saved keyboard height (~290–320dp)
/// - **Full-View Expanded Detent**: 90% of screen height
/// - **Dismiss Threshold**: dragging below 65% of compact height dismisses smoothly (180ms)
/// - **Unified Scroll-to-Expand Handoff**: upward scroll in Compact expands to Full-View;
///   downward overscroll at `pixels == 0.0` in Full-View collapses smoothly to Compact.
class ExpandableEmojiSheet extends StatefulWidget {
  final Widget Function(
    BuildContext context,
    VoidCallback expandToFullView,
    ScrollPhysics gridPhysics,
  ) builder;
  final VoidCallback onDismiss;
  final double? compactHeight;

  const ExpandableEmojiSheet({
    super.key,
    required this.builder,
    required this.onDismiss,
    this.compactHeight,
  });

  @override
  State<ExpandableEmojiSheet> createState() => _ExpandableEmojiSheetState();
}

class _ExpandableEmojiSheetState extends State<ExpandableEmojiSheet>
    with SingleTickerProviderStateMixin {
  late double _currentHeight;
  EmojiSheetDetent _detent = EmojiSheetDetent.compact;
  bool _isDragging = false;
  bool _isDismissing = false;
  double _expandAccumulator = 0.0;
  double _overscrollAccumulator = 0.0;

  double _compactHeightFor(BuildContext context) {
    final screenH = MediaQuery.sizeOf(context).height;
    final desired = widget.compactHeight ?? KeyboardHeightTracker.compactHeight;
    return desired.clamp(260.0, screenH * 0.45);
  }

  double _expandedHeightFor(BuildContext context) {
    final media = MediaQuery.of(context);
    final usable =
        media.size.height - media.padding.top - media.viewInsets.bottom - 96.0;
    final desired = (media.size.height - media.viewInsets.bottom) * 0.78;
    return desired.clamp(220.0, usable.clamp(220.0, media.size.height));
  }

  @override
  void initState() {
    super.initState();
    _currentHeight = widget.compactHeight ?? KeyboardHeightTracker.compactHeight;
  }

  void _expandToFullView() {
    if (!mounted || _detent == EmojiSheetDetent.expanded) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isDragging = false;
      _detent = EmojiSheetDetent.expanded;
      _currentHeight = _expandedHeightFor(context);
    });
  }

  void _collapseToCompact() {
    if (!mounted || _detent == EmojiSheetDetent.compact) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isDragging = false;
      _detent = EmojiSheetDetent.compact;
      _currentHeight = _compactHeightFor(context);
    });
  }

  Future<void> _animateDismiss() async {
    if (_isDismissing) return;
    _isDismissing = true;
    HapticFeedback.lightImpact();
    setState(() {
      _isDragging = false;
      _currentHeight = 0.0;
    });
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (mounted) widget.onDismiss();
  }

  void _onVerticalDragStart(DragStartDetails details) {
    setState(() => _isDragging = true);
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    final maxH = _expandedHeightFor(context);
    setState(() {
      _currentHeight = (_currentHeight - details.delta.dy).clamp(0.0, maxH);
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final compactH = _compactHeightFor(context);
    final expandedH = _expandedHeightFor(context);
    final dismissThreshold = compactH * 0.65;
    final velocity = details.primaryVelocity ?? 0.0;

    if (velocity > 950 && _detent == EmojiSheetDetent.compact) {
      _animateDismiss();
      return;
    }
    if (velocity > 950 && _detent == EmojiSheetDetent.expanded) {
      _collapseToCompact();
      return;
    }
    if (velocity < -900) {
      _expandToFullView();
      return;
    }

    if (_currentHeight < dismissThreshold) {
      _animateDismiss();
    } else if (_currentHeight > (compactH + expandedH) * 0.52) {
      _expandToFullView();
    } else {
      setState(() {
        _isDragging = false;
        _detent = EmojiSheetDetent.compact;
        _currentHeight = compactH;
      });
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    // Only intercept vertical scroll notifications from inner grids
    if (notification.metrics.axis != Axis.vertical) return false;

    if (notification is ScrollEndNotification) {
      _expandAccumulator = 0.0;
      _overscrollAccumulator = 0.0;
      return false;
    }

    if (_detent == EmojiSheetDetent.compact) {
      // Require intentional upward scroll (~120dp) before expanding to Full-View
      if (notification is ScrollUpdateNotification &&
          (notification.scrollDelta ?? 0) > 0 &&
          notification.dragDetails != null) {
        _expandAccumulator += notification.scrollDelta!;
        if (_expandAccumulator > 120.0) {
          _expandAccumulator = 0.0;
          _expandToFullView();
          return true;
        }
      } else if (notification is OverscrollNotification &&
          notification.overscroll > 0) {
        _expandAccumulator += notification.overscroll;
        if (_expandAccumulator > 72.0) {
          _expandAccumulator = 0.0;
          _expandToFullView();
          return true;
        }
      }
    } else if (_detent == EmojiSheetDetent.expanded) {
      // Require deliberate downward pull (~64dp) at pixels == 0.0 to collapse
      if (notification is OverscrollNotification &&
          notification.metrics.pixels <= 0.0 &&
          notification.overscroll < 0) {
        _overscrollAccumulator += notification.overscroll.abs();
        if (_overscrollAccumulator > 64.0) {
          _overscrollAccumulator = 0.0;
          _collapseToCompact();
          return true;
        }
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final compactH = _compactHeightFor(context);
    final expandedH = _expandedHeightFor(context);
    final targetHeight = _isDragging || _isDismissing
        ? _currentHeight
        : (_detent == EmojiSheetDetent.expanded ? expandedH : compactH);

    const gridPhysics = ClampingScrollPhysics();

    return AnimatedContainer(
      duration: _isDragging
          ? Duration.zero
          : Duration(milliseconds: _isDismissing ? 200 : 300),
      curve: Curves.easeOutQuart,
      height: targetHeight,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: _detent == EmojiSheetDetent.expanded
            ? const BorderRadius.vertical(top: Radius.circular(20))
            : BorderRadius.zero,
        border: Border(
          top: BorderSide(color: colors.border.withValues(alpha: 0.6), width: 0.5),
        ),
      ),
      child: Column(
        children: [
          // Drag handle zone (also supports tap-to-toggle detent)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: _onVerticalDragStart,
            onVerticalDragUpdate: _onVerticalDragUpdate,
            onVerticalDragEnd: _onVerticalDragEnd,
            onVerticalDragCancel: () => _onVerticalDragEnd(DragEndDetails()),
            onTap: () {
              if (_detent == EmojiSheetDetent.compact) {
                _expandToFullView();
              } else {
                _collapseToCompact();
              }
            },
            child: SizedBox(
              width: double.infinity,
              height: 36,
              child: Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.textMuted.withValues(alpha: 0.38),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleScrollNotification,
              child: widget.builder(context, _expandToFullView, gridPhysics),
            ),
          ),
        ],
      ),
    );
  }
}
