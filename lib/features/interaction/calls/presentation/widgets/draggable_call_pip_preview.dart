import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Draggable 4-corner spring-snapping preview PiP inside an active video call.
class DraggableCallPipPreview extends StatefulWidget {
  final VideoTrack track;
  final bool isMirrored;
  final bool isMuted;
  final bool isDesktop;
  final VoidCallback onSwapStreams;
  final VoidCallback? onFlipCamera;

  const DraggableCallPipPreview({
    super.key,
    required this.track,
    required this.isMirrored,
    required this.isMuted,
    required this.isDesktop,
    required this.onSwapStreams,
    this.onFlipCamera,
  });

  static const IconData _micOffIcon = LucideIcons.micOff;
  static const IconData _flipIcon = LucideIcons.switchCamera;

  @override
  State<DraggableCallPipPreview> createState() =>
      _DraggableCallPipPreviewState();
}

class _DraggableCallPipPreviewState extends State<DraggableCallPipPreview> {
  Alignment _corner = Alignment.topRight;
  Offset _dragDelta = Offset.zero;
  bool _dragging = false;

  void _snapToNearestCorner(Size bounds) {
    final baseX = _corner.x * (bounds.width / 2);
    final baseY = _corner.y * (bounds.height / 2);
    final nextX = baseX + _dragDelta.dx;
    final nextY = baseY + _dragDelta.dy;
    final snapRight = nextX >= 0;
    final snapBottom = nextY >= 0;
    setState(() {
      _dragging = false;
      _dragDelta = Offset.zero;
      _corner = Alignment(snapRight ? 1.0 : -1.0, snapBottom ? 1.0 : -1.0);
    });
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final pipW = widget.isDesktop ? 204.0 : 114.0;
    final pipH = widget.isDesktop ? 124.0 : 162.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 78, 14, 128),
            child: AnimatedAlign(
              duration: _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 280),
              curve: Curves.easeOutBack,
              alignment: _corner,
              child: Transform.translate(
                offset: _dragDelta,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onSwapStreams();
                    },
                    onPanStart: (_) => setState(() => _dragging = true),
                    onPanUpdate: (d) =>
                        setState(() => _dragDelta += d.delta),
                    onPanEnd: (_) => _snapToNearestCorner(constraints.biggest),
                    child: Container(
                      width: pipW,
                      height: pipH,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.42),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16.6),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            VideoTrackRenderer(
                              widget.track,
                              fit: VideoViewFit.cover,
                              mirrorMode: widget.isMirrored
                                  ? VideoViewMirrorMode.mirror
                                  : VideoViewMirrorMode.off,
                            ),
                            if (widget.isMuted)
                              Positioned(
                                left: 6,
                                bottom: 6,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.62),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    DraggableCallPipPreview._micOffIcon,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            if (widget.onFlipCamera != null)
                              Positioned(
                                right: 6,
                                bottom: 6,
                                child: GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    widget.onFlipCamera!();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.58),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      DraggableCallPipPreview._flipIcon,
                                      size: 13,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
