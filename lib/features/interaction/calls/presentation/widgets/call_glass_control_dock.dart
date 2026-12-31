import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/core/theme/app_colors.dart';

/// Stationary Warm Satin Glass floating control dock for active voice & video calls.
class CallGlassControlDock extends StatelessWidget {
  final bool isMuted;
  final CallAudioRoute audioRoute;
  final bool isLocalVideoEnabled;
  final bool isVideoUpgradePending;
  final bool isScreenSharing;
  final bool isMobile;
  final VoidCallback onToggleMute;
  final VoidCallback onAudioRouteOrDevices;
  final VoidCallback onToggleVideo;
  final VoidCallback? onSwitchCamera;
  final VoidCallback? onToggleScreenShare;
  final VoidCallback onEndCall;

  const CallGlassControlDock({
    super.key,
    required this.isMuted,
    required this.audioRoute,
    required this.isLocalVideoEnabled,
    required this.isVideoUpgradePending,
    required this.isScreenSharing,
    required this.isMobile,
    required this.onToggleMute,
    required this.onAudioRouteOrDevices,
    required this.onToggleVideo,
    this.onSwitchCamera,
    this.onToggleScreenShare,
    required this.onEndCall,
  });

  static const IconData _micIcon = LucideIcons.mic;
  static const IconData _micOffIcon = LucideIcons.micOff;
  static const IconData _speakerIcon = LucideIcons.volume2;
  static const IconData _earpieceIcon = LucideIcons.phone;
  static const IconData _bluetoothIcon = LucideIcons.bluetooth;
  static const IconData _headsetIcon = LucideIcons.headphones;
  static const IconData _slidersIcon = LucideIcons.slidersHorizontal;
  static const IconData _videoIcon = LucideIcons.video;
  static const IconData _videoOffIcon = LucideIcons.videoOff;
  static const IconData _flipCameraIcon = LucideIcons.switchCamera;
  static const IconData _screenShareIcon = LucideIcons.screenShare;
  static const IconData _screenShareOffIcon = LucideIcons.screenShareOff;
  static const IconData _phoneOffIcon = LucideIcons.phoneOff;

  IconData _audioIcon() {
    if (!isMobile) return _slidersIcon;
    return switch (audioRoute) {
      CallAudioRoute.speaker => _speakerIcon,
      CallAudioRoute.bluetooth => _bluetoothIcon,
      CallAudioRoute.wiredHeadset => _headsetIcon,
      CallAudioRoute.earpiece => _earpieceIcon,
    };
  }

  String _audioLabel() {
    if (!isMobile) return 'Devices';
    return switch (audioRoute) {
      CallAudioRoute.speaker => 'Speaker',
      CallAudioRoute.bluetooth => 'Bluetooth',
      CallAudioRoute.wiredHeadset => 'Headset',
      CallAudioRoute.earpiece => 'Audio',
    };
  }

  @override
  Widget build(BuildContext context) {
    final audioActive = isMobile && audioRoute != CallAudioRoute.earpiece;

    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF141B2D).withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _DockButton(
                icon: isMuted ? _micOffIcon : _micIcon,
                label: isMuted ? 'Unmute' : 'Mute',
                isActive: isMuted,
                onTap: onToggleMute,
              ),
              const SizedBox(width: 10),
              _DockButton(
                icon: _audioIcon(),
                label: _audioLabel(),
                isActive: audioActive,
                onTap: onAudioRouteOrDevices,
              ),
              const SizedBox(width: 10),
              _DockButton(
                icon: isLocalVideoEnabled ? _videoIcon : _videoOffIcon,
                label: isVideoUpgradePending
                    ? 'Switching'
                    : (isLocalVideoEnabled ? 'Camera' : 'Video'),
                isActive: isLocalVideoEnabled || isVideoUpgradePending,
                onTap: onToggleVideo,
              ),
              if (isMobile && isLocalVideoEnabled && onSwitchCamera != null) ...[
                const SizedBox(width: 10),
                _DockButton(
                  icon: _flipCameraIcon,
                  label: 'Flip',
                  isActive: false,
                  onTap: onSwitchCamera!,
                ),
              ],
              if (!isMobile && onToggleScreenShare != null) ...[
                const SizedBox(width: 10),
                _DockButton(
                  icon: isScreenSharing ? _screenShareOffIcon : _screenShareIcon,
                  label: isScreenSharing ? 'Stop' : 'Share',
                  isActive: isScreenSharing,
                  onTap: onToggleScreenShare!,
                ),
              ],
              const SizedBox(width: 12),
              _DockButton(
                icon: _phoneOffIcon,
                label: 'End',
                isDanger: true,
                onTap: onEndCall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final bool isDanger;
  final VoidCallback onTap;

  const _DockButton({
    required this.icon,
    required this.label,
    this.isActive = false,
    this.isDanger = false,
    required this.onTap,
  });

  @override
  State<_DockButton> createState() => _DockButtonState();
}

class _DockButtonState extends State<_DockButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDanger
        ? AppColors.crimson
        : widget.isActive
            ? const Color(0xFFFAF9F6)
            : Colors.white.withValues(alpha: _hovered ? 0.20 : 0.12);
    final fg = widget.isDanger
        ? Colors.white
        : widget.isActive
            ? const Color(0xFF0F172A)
            : Colors.white;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
              ),
              child: Icon(widget.icon, color: fg, size: 22),
            ),
            const SizedBox(height: 5),
            Text(
              widget.label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.82),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
