import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';

/// Draggable 4-corner spring-snapping in-app floating video call PiP widget
/// mounted above routes when the user minimizes an active video call.
class FloatingVideoCallPip extends StatefulWidget {
  final VideoTrack? remoteVideoTrack;
  final VideoTrack? localVideoTrack;
  final String peerName;
  final String durationText;
  final bool isMuted;
  final bool isDesktop;
  final VoidCallback onExpand;
  final VoidCallback onToggleMute;
  final VoidCallback onEndCall;

  const FloatingVideoCallPip({
    super.key,
    required this.remoteVideoTrack,
    required this.localVideoTrack,
    required this.peerName,
    required this.durationText,
    required this.isMuted,
    required this.isDesktop,
    required this.onExpand,
    required this.onToggleMute,
    required this.onEndCall,
  });

  static const IconData _micIcon = LucideIcons.mic;
  static const IconData _micOffIcon = LucideIcons.micOff;
  static const IconData _phoneOffIcon = LucideIcons.phoneOff;
  static const IconData _expandIcon = LucideIcons.maximize2;

  @override
  State<FloatingVideoCallPip> createState() => _FloatingVideoCallPipState();
}

class _FloatingVideoCallPipState extends State<FloatingVideoCallPip> {
  Alignment _corner = Alignment.bottomRight;
  Offset _dragDelta = Offset.zero;
  bool _dragging = false;
  bool _hovered = false;

  void _snap(Size bounds) {
    final baseX = _corner.x * (bounds.width / 2);
    final baseY = _corner.y * (bounds.height / 2);
    final nextX = baseX + _dragDelta.dx;
    final nextY = baseY + _dragDelta.dy;
    setState(() {
      _dragging = false;
      _dragDelta = Offset.zero;
      _corner = Alignment(nextX >= 0 ? 1.0 : -1.0, nextY >= 0 ? 1.0 : -1.0);
    });
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.isDesktop ? 248.0 : 128.0;
    final h = widget.isDesktop ? 150.0 : 184.0;
    final activeTrack = widget.remoteVideoTrack ?? widget.localVideoTrack;
    final isLocalOnly =
        widget.remoteVideoTrack == null && widget.localVideoTrack != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 70, 14, 86),
            child: AnimatedAlign(
              duration: _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 280),
              curve: Curves.easeOutBack,
              alignment: _corner,
              child: Transform.translate(
                offset: _dragDelta,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _hovered = true),
                  onExit: (_) => setState(() => _hovered = false),
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onExpand();
                    },
                    onPanStart: (_) => setState(() => _dragging = true),
                    onPanUpdate: (d) =>
                        setState(() => _dragDelta += d.delta),
                    onPanEnd: (_) => _snap(constraints.biggest),
                    child: Container(
                      width: w,
                      height: h,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.24),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 22,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16.8),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (activeTrack != null)
                              VideoTrackRenderer(
                                activeTrack,
                                fit: VideoViewFit.cover,
                                mirrorMode: isLocalOnly
                                    ? VideoViewMirrorMode.mirror
                                    : VideoViewMirrorMode.off,
                              )
                            else
                              Center(
                                child: Text(
                                  widget.peerName.isNotEmpty
                                      ? widget.peerName[0].toUpperCase()
                                      : 'Q',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 32,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 6,
                              left: 8,
                              right: 8,
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.56),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      widget.durationText,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (!widget.isDesktop || _hovered)
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: 0.56),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        FloatingVideoCallPip._expandIcon,
                                        size: 12,
                                        color: Colors.white,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (!widget.isDesktop || _hovered)
                              Positioned(
                                bottom: 8,
                                left: 0,
                                right: 0,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    _PipMiniBtn(
                                      icon: widget.isMuted
                                          ? FloatingVideoCallPip._micOffIcon
                                          : FloatingVideoCallPip._micIcon,
                                      color: widget.isMuted
                                          ? Colors.white
                                          : Colors.black.withValues(alpha: 0.62),
                                      iconColor: widget.isMuted
                                          ? const Color(0xFF0F172A)
                                          : Colors.white,
                                      onTap: widget.onToggleMute,
                                    ),
                                    const SizedBox(width: 10),
                                    _PipMiniBtn(
                                      icon: FloatingVideoCallPip._phoneOffIcon,
                                      color: AppColors.crimson,
                                      iconColor: Colors.white,
                                      onTap: widget.onEndCall,
                                    ),
                                  ],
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

class _PipMiniBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;

  const _PipMiniBtn({
    required this.icon,
    required this.color,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icon, size: 16, color: iconColor),
      ),
    );
  }
}
