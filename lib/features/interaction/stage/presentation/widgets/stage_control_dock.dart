import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_audio_route_sheet.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/desktop_call_devices_popover.dart';

/// Warm Satin Glass bottom control dock for Live Stages & Community Voice Channels.
/// Reuses [CallAudioRouteSheet] on mobile and [DesktopCallDevicesPopover] on desktop.
class StageControlDock extends StatelessWidget {
  final bool canSpeak;
  final bool isMuted;
  final bool isHandRaised;
  final Room? room;
  final CallAudioRoute activeRoute;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleHand;
  final ValueChanged<String> onReaction;
  final ValueChanged<CallAudioRoute> onSelectRoute;
  final VoidCallback onLeave;

  const StageControlDock({
    super.key,
    required this.canSpeak,
    required this.isMuted,
    required this.isHandRaised,
    required this.room,
    required this.activeRoute,
    required this.onToggleMic,
    required this.onToggleHand,
    required this.onReaction,
    required this.onSelectRoute,
    required this.onLeave,
  });

  static const IconData _micIcon = LucideIcons.mic;
  static const IconData _micOffIcon = LucideIcons.micOff;
  static const IconData _handIcon = LucideIcons.hand;
  static const IconData _speakerIcon = LucideIcons.volume2;
  static const IconData _smileIcon = LucideIcons.smile;
  static const IconData _phoneOffIcon = LucideIcons.phoneOff;

  bool get _isDesktop =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  Future<void> _openAudioPicker(BuildContext context) async {
    HapticFeedback.selectionClick();
    if (_isDesktop) {
      await DesktopCallDevicesPopover.show(
        context,
        room: room,
        isVideoCall: false,
      );
      return;
    }
    final routes = await CallHardwareService.instance.getAvailableAudioRoutes();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => CallAudioRouteSheet(
        routes: routes,
        activeRoute: activeRoute,
        onSelect: onSelectRoute,
      ),
    );
  }

  void _openReactions(BuildContext context) {
    HapticFeedback.selectionClick();
    const emojis = ['🔥', '🙏', '👏', '❤️', '😂'];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFF101828).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: emojis
                .map(
                  (e) => IconButton(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.of(ctx).pop();
                      onReaction(e);
                    },
                    icon: Text(e, style: const TextStyle(fontSize: 26)),
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _DockButton(
                    icon: _speakerIcon,
                    tooltip: 'Audio output',
                    onPressed: () => _openAudioPicker(context),
                  ),
                  if (canSpeak)
                    _DockButton(
                      icon: isMuted ? _micOffIcon : _micIcon,
                      tooltip: isMuted ? 'Unmute' : 'Mute',
                      active: !isMuted,
                      activeColor: AppColors.emerald,
                      background: isMuted
                          ? AppColors.coral.withValues(alpha: 0.22)
                          : Colors.white.withValues(alpha: 0.14),
                      iconColor: isMuted ? AppColors.coral : Colors.white,
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        onToggleMic();
                      },
                    )
                  else
                    _DockButton(
                      icon: _handIcon,
                      tooltip: isHandRaised ? 'Lower hand' : 'Raise hand',
                      active: isHandRaised,
                      activeColor: AppColors.amber,
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        onToggleHand();
                      },
                    ),
                  _DockButton(
                    icon: _smileIcon,
                    tooltip: 'React',
                    onPressed: () => _openReactions(context),
                  ),
                  _DockButton(
                    icon: _phoneOffIcon,
                    tooltip: 'Leave',
                    background: AppColors.coral,
                    iconColor: Colors.white,
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      onLeave();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;
  final Color activeColor;
  final Color? background;
  final Color? iconColor;

  const _DockButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.activeColor = AppColors.emerald,
    this.background,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final bg = background ??
        (active ? activeColor.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.12));
    final fg = iconColor ?? (active ? activeColor : Colors.white);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 50,
            height: 50,
            child: Icon(icon, size: 22, color: fg),
          ),
        ),
      ),
    );
  }
}
