import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:video_player/video_player.dart';

/// Manages a single draggable Picture-in-Picture (PiP) floating video overlay
/// that persists across navigation until dismissed or expanded back to fullscreen.
class PipVideoManager {
  PipVideoManager._();
  static final PipVideoManager instance = PipVideoManager._();

  OverlayEntry? _entry;
  VideoPlayerController? _controller;

  bool get isActive => _entry != null;

  void show({
    required BuildContext context,
    required VideoPlayerController controller,
    required VoidCallback onExpand,
  }) {
    dismiss(disposeController: false);
    _controller = controller;
    final overlay = Overlay.of(context, rootOverlay: true);
    _entry = OverlayEntry(
      builder: (_) => _FloatingPipWindow(
        controller: controller,
        onExpand: () {
          dismiss(disposeController: false);
          onExpand();
        },
        onClose: () => dismiss(disposeController: true),
      ),
    );
    overlay.insert(_entry!);
  }

  void dismiss({bool disposeController = true}) {
    _entry?.remove();
    _entry = null;
    if (disposeController) {
      _controller?.dispose();
    }
    _controller = null;
  }
}

class _FloatingPipWindow extends StatefulWidget {
  final VideoPlayerController controller;
  final VoidCallback onExpand;
  final VoidCallback onClose;

  const _FloatingPipWindow({
    required this.controller,
    required this.onExpand,
    required this.onClose,
  });

  @override
  State<_FloatingPipWindow> createState() => _FloatingPipWindowState();
}

class _FloatingPipWindowState extends State<_FloatingPipWindow> {
  static const double _width = 188;
  static const double _height = 114;

  Offset _position = const Offset(16, 96);
  bool _showControls = true;

  void _snapToNearestEdge(Size screen) {
    final centerX = _position.dx + _width / 2;
    final targetX = centerX < screen.width / 2 ? 12.0 : screen.width - _width - 12.0;
    final clampedY = _position.dy.clamp(64.0, screen.height - _height - 96.0);
    setState(() => _position = Offset(targetX, clampedY));
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    return Positioned(
      left: _position.dx.clamp(8.0, screen.width - _width - 8.0),
      top: _position.dy.clamp(48.0, screen.height - _height - 48.0),
      child: GestureDetector(
        onPanUpdate: (d) => setState(() => _position += d.delta),
        onPanEnd: (_) => _snapToNearestEdge(screen),
        onTap: () => setState(() => _showControls = !_showControls),
        child: Material(
          color: Colors.transparent,
          elevation: 14,
          borderRadius: BorderRadius.circular(14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: _width,
              height: _height,
              decoration: BoxDecoration(
                color: Colors.black,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.2),
                  width: 1,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: widget.controller,
                builder: (context, value, _) {
                  final isMuted = value.volume == 0;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      if (value.isInitialized)
                        FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: value.size.width,
                            height: value.size.height,
                            child: VideoPlayer(widget.controller),
                          ),
                        ),
                      if (_showControls)
                        Container(color: Colors.black.withValues(alpha: 0.35)),
                      if (_showControls)
                        Positioned(
                          top: 4,
                          left: 4,
                          right: 4,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _miniIconBtn(
                                icon: LucideIcons.maximize2,
                                tooltip: 'Expand',
                                onTap: widget.onExpand,
                              ),
                              _miniIconBtn(
                                icon: LucideIcons.x,
                                tooltip: 'Close PiP',
                                onTap: widget.onClose,
                              ),
                            ],
                          ),
                        ),
                      if (_showControls)
                        Center(
                          child: _miniIconBtn(
                            icon: value.isPlaying
                                ? LucideIcons.pause
                                : LucideIcons.play,
                            tooltip: value.isPlaying ? 'Pause' : 'Play',
                            size: 22,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              if (value.isPlaying) {
                                widget.controller.pause();
                              } else {
                                widget.controller.play();
                              }
                            },
                          ),
                        ),
                      if (_showControls)
                        Positioned(
                          bottom: 4,
                          right: 4,
                          child: _miniIconBtn(
                            icon: isMuted
                                ? LucideIcons.volumeX
                                : LucideIcons.volume2,
                            tooltip: isMuted ? 'Unmute' : 'Mute',
                            onTap: () =>
                                widget.controller.setVolume(isMuted ? 1.0 : 0.0),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniIconBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    double size = 16,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Tooltip(
        message: tooltip,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: size),
        ),
      ),
    );
  }
}
