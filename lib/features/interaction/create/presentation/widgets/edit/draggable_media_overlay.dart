import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/widgets/media_overlay_content.dart';
import 'package:quest/features/interaction/create/presentation/widgets/edit/caption_snap_guides.dart';

/// 60/120fps draggable, pinch-resizable, and rotatable caption or sticker
/// overlay with magnetic center/rotation snapping and trash-zone shrink.
///
/// Uses an internal [ValueNotifier] during active gestures so the parent
/// preview screen (and underlying `VideoPlayer`) never rebuilds mid-drag.
class DraggableMediaOverlay extends StatefulWidget {
  final MediaOverlayItem item;
  final Size canvasSize;
  final ValueChanged<MediaOverlayItem> onChanged;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final void Function(bool isDragging, bool isOverTrash)? onDragStateChanged;
  final ValueNotifier<SnapGuideState>? snapGuidesNotifier;
  final VoidCallback onDelete;

  const DraggableMediaOverlay({
    super.key,
    required this.item,
    required this.canvasSize,
    required this.onChanged,
    this.onTap,
    this.onDoubleTap,
    this.onDragStateChanged,
    this.snapGuidesNotifier,
    required this.onDelete,
  });

  @override
  State<DraggableMediaOverlay> createState() => _DraggableMediaOverlayState();
}

class _DraggableMediaOverlayState extends State<DraggableMediaOverlay> {
  static const double _centerSnapPx = 8.0;
  static const double _rotationSnapRad = 0.07; // ~4 degrees
  static const double _trashThresholdY = 0.85;

  late final ValueNotifier<MediaOverlayItem> _liveItem;
  late final ValueNotifier<bool> _isOverTrash;

  Offset _startFocalPoint = Offset.zero;
  double _startX = 0.5;
  double _startY = 0.5;
  double _startScale = 1.0;
  double _startRotation = 0.0;

  bool _wasSnappedX = false;
  bool _wasSnappedY = false;
  bool _wasSnappedRot = false;
  bool _wasOverTrash = false;

  @override
  void initState() {
    super.initState();
    _liveItem = ValueNotifier<MediaOverlayItem>(widget.item);
    _isOverTrash = ValueNotifier<bool>(false);
  }

  @override
  void didUpdateWidget(covariant DraggableMediaOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item != widget.item) {
      _liveItem.value = widget.item;
    }
  }

  @override
  void dispose() {
    _liveItem.dispose();
    _isOverTrash.dispose();
    super.dispose();
  }

  void _onScaleStart(ScaleStartDetails details) {
    final current = _liveItem.value;
    _startFocalPoint = details.focalPoint;
    _startX = current.x;
    _startY = current.y;
    _startScale = current.scale;
    _startRotation = current.rotation;
    _wasSnappedX = false;
    _wasSnappedY = false;
    _wasSnappedRot = false;
    _wasOverTrash = false;
    widget.onDragStateChanged?.call(true, false);
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final w = widget.canvasSize.width > 0 ? widget.canvasSize.width : 1.0;
    final h = widget.canvasSize.height > 0 ? widget.canvasSize.height : 1.0;
    final delta = details.focalPoint - _startFocalPoint;
    final current = _liveItem.value;

    final isClassicBar = current.type == MediaOverlayType.caption &&
        current.styleMode == CaptionStyleMode.classicBar;

    var nextX = isClassicBar
        ? 0.5
        : (_startX + (delta.dx / w)).clamp(0.05, 0.95);
    var nextY = (_startY + (delta.dy / h)).clamp(0.06, 0.94);
    var nextScale = isClassicBar
        ? 1.0
        : (_startScale * details.scale).clamp(0.4, 4.0);
    var nextRotation = isClassicBar ? 0.0 : (_startRotation + details.rotation);

    // Magnetic snapping
    var snappedX = false;
    var snappedY = false;
    var snappedRot = false;

    if (!isClassicBar && ((nextX - 0.5).abs() * w) <= _centerSnapPx) {
      nextX = 0.5;
      snappedX = true;
    }
    if (((nextY - 0.5).abs() * h) <= _centerSnapPx) {
      nextY = 0.5;
      snappedY = true;
    }
    if (!isClassicBar && nextRotation.abs() <= _rotationSnapRad) {
      nextRotation = 0.0;
      snappedRot = true;
    }

    if ((snappedX && !_wasSnappedX) ||
        (snappedY && !_wasSnappedY) ||
        (snappedRot && !_wasSnappedRot)) {
      HapticFeedback.selectionClick();
    }
    _wasSnappedX = snappedX;
    _wasSnappedY = snappedY;
    _wasSnappedRot = snappedRot;

    widget.snapGuidesNotifier?.value = SnapGuideState(
      snappedX: snappedX,
      snappedY: snappedY,
      snappedRotation: snappedRot,
    );

    final overTrash = nextY > _trashThresholdY;
    if (overTrash != _wasOverTrash) {
      _wasOverTrash = overTrash;
      _isOverTrash.value = overTrash;
      if (overTrash) HapticFeedback.mediumImpact();
      widget.onDragStateChanged?.call(true, overTrash);
    }

    _liveItem.value = current.copyWith(
      x: nextX,
      y: nextY,
      scale: nextScale,
      rotation: nextRotation,
    );
  }

  void _onScaleEnd(ScaleEndDetails details) {
    widget.snapGuidesNotifier?.value = SnapGuideState.none;
    final shouldDelete = _wasOverTrash;
    _wasOverTrash = false;
    _isOverTrash.value = false;
    widget.onDragStateChanged?.call(false, false);

    if (shouldDelete) {
      HapticFeedback.heavyImpact();
      widget.onDelete();
    } else {
      widget.onChanged(_liveItem.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.canvasSize.width;
    final h = widget.canvasSize.height;

    return ValueListenableBuilder<MediaOverlayItem>(
      valueListenable: _liveItem,
      builder: (context, item, _) {
        final isClassicBar = item.type == MediaOverlayType.caption &&
            item.styleMode == CaptionStyleMode.classicBar;

        final content = ValueListenableBuilder<bool>(
          valueListenable: _isOverTrash,
          builder: (context, overTrash, child) {
            return AnimatedScale(
              scale: overTrash ? 0.6 : 1.0,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOut,
              child: AnimatedOpacity(
                opacity: overTrash ? 0.5 : 1.0,
                duration: const Duration(milliseconds: 140),
                child: child,
              ),
            );
          },
          child: Listener(
            onPointerSignal: (event) {
              if (event is! PointerScrollEvent || isClassicBar) return;
              final current = _liveItem.value;
              final isShift = HardwareKeyboard.instance.isShiftPressed;
              final delta = event.scrollDelta.dy;
              final updated = isShift
                  ? current.copyWith(
                      rotation: current.rotation + (delta > 0 ? 0.08 : -0.08),
                    )
                  : current.copyWith(
                      scale: (current.scale * (delta > 0 ? 0.92 : 1.08))
                          .clamp(0.4, 4.0),
                    );
              _liveItem.value = updated;
              widget.onChanged(updated);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              onDoubleTap: widget.onDoubleTap,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onScaleEnd: _onScaleEnd,
              child: MediaOverlayContent(
                item: item,
                maxWidth: isClassicBar ? w : w * 0.84,
              ),
            ),
          ),
        );

        if (isClassicBar) {
          return Positioned(
            left: 0,
            right: 0,
            top: (item.y * h) - 24,
            child: content,
          );
        }

        return Positioned(
          left: item.x * w,
          top: item.y * h,
          child: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: Transform.rotate(
              angle: item.rotation,
              child: Transform.scale(
                scale: item.scale,
                child: content,
              ),
            ),
          ),
        );
      },
    );
  }
}
