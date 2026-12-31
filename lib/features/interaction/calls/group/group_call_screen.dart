import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/audio/stage_audio_service.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/data/active_call_state.dart';
import 'package:quest/features/interaction/calls/group/group_call_grid.dart';
import 'package:quest/features/interaction/calls/group/group_call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_ambient_backdrop.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_audio_route_sheet.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/desktop_call_devices_popover.dart';

/// Atmospheric Ambient Glow + Warm Satin Glass Group Voice/Video Call screen.
class GroupCallScreen extends ConsumerStatefulWidget {
  final String chatRoomId;
  const GroupCallScreen({super.key, required this.chatRoomId});

  @override
  ConsumerState<GroupCallScreen> createState() => _GroupCallScreenState();
}

class _GroupCallScreenState extends ConsumerState<GroupCallScreen> {
  static const IconData _chevronDownIcon = LucideIcons.chevronDown;
  static const IconData _micIcon = LucideIcons.mic;
  static const IconData _micOffIcon = LucideIcons.micOff;
  static const IconData _videoIcon = LucideIcons.video;
  static const IconData _videoOffIcon = LucideIcons.videoOff;
  static const IconData _monitorIcon = LucideIcons.monitorUp;
  static const IconData _speakerIcon = LucideIcons.volume2;
  static const IconData _phoneOffIcon = LucideIcons.phoneOff;

  bool get _isDesktop =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  void _minimize() {
    ref.read(groupCallProvider(widget.chatRoomId).notifier).setMinimized(true);
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _leave() async {
    await ref.read(groupCallProvider(widget.chatRoomId).notifier).leaveCall();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _openAudioPicker(
    BuildContext context,
    StageAudioService audioService,
  ) async {
    if (_isDesktop) {
      await DesktopCallDevicesPopover.show(
        context,
        room: audioService.room,
        isVideoCall: true,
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
        activeRoute: audioService.activeAudioRoute,
        onSelect: (r) => ref
            .read(groupCallProvider(widget.chatRoomId).notifier)
            .setAudioRoute(r),
      ),
    );
  }

  final FocusNode _shortcutFocus = FocusNode(debugLabel: 'group_call_shortcuts');

  @override
  void dispose() {
    _shortcutFocus.dispose();
    super.dispose();
  }

  bool _isTextInputFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx != null && ctx.widget is EditableText;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _isTextInputFocused()) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyM) {
      ref.read(groupCallProvider(widget.chatRoomId).notifier).toggleMic();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _minimize();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final asyncCall = ref.watch(groupCallProvider(widget.chatRoomId));
    final audioService = ref.watch(stageAudioServiceProvider);

    return Focus(
      focusNode: _shortcutFocus,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
      backgroundColor: const Color(0xFF070B16),
      body: asyncCall.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.emerald),
        ),
        error: (err, _) => SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Could not join group call',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    err.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      if (context.canPop()) context.pop();
                    },
                    child: const Text('Go Back'),
                  ),
                ],
              ),
            ),
          ),
        ),
        data: (call) {
          final notifier =
              ref.read(groupCallProvider(widget.chatRoomId).notifier);
          return CallAmbientBackdrop(
            avatarUrl: call.participants.firstOrNull?.avatar,
            phase: CallPhase.connected,
            isPeerSpeaking: call.hasActiveSpeaker,
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: _minimize,
                          tooltip: 'Minimize',
                          icon: const Icon(
                            _chevronDownIcon,
                            color: Colors.white,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                call.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${call.participants.length} in call',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontSize: 12,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: GroupCallGrid(participants: call.participants),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(30),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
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
                              _GroupDockBtn(
                                icon: _speakerIcon,
                                tooltip: 'Audio device',
                                onTap: () =>
                                    _openAudioPicker(context, audioService),
                              ),
                              _GroupDockBtn(
                                icon: call.isMicMuted ? _micOffIcon : _micIcon,
                                tooltip: call.isMicMuted ? 'Unmute' : 'Mute',
                                background: call.isMicMuted
                                    ? AppColors.coral.withValues(alpha: 0.24)
                                    : null,
                                iconColor: call.isMicMuted
                                    ? AppColors.coral
                                    : Colors.white,
                                onTap: notifier.toggleMic,
                              ),
                              _GroupDockBtn(
                                icon: call.isCameraOn
                                    ? _videoIcon
                                    : _videoOffIcon,
                                tooltip: 'Camera',
                                background: call.isCameraOn
                                    ? AppColors.emerald.withValues(alpha: 0.24)
                                    : null,
                                iconColor: call.isCameraOn
                                    ? AppColors.emerald
                                    : Colors.white,
                                onTap: notifier.toggleCamera,
                              ),
                              if (_isDesktop)
                                _GroupDockBtn(
                                  icon: _monitorIcon,
                                  tooltip: 'Share screen',
                                  background: call.isScreenSharing
                                      ? AppColors.skyBlue.withValues(alpha: 0.24)
                                      : null,
                                  iconColor: call.isScreenSharing
                                      ? AppColors.skyBlue
                                      : Colors.white,
                                  onTap: notifier.toggleScreenShare,
                                ),
                              _GroupDockBtn(
                                icon: _phoneOffIcon,
                                tooltip: 'Leave',
                                background: AppColors.coral,
                                iconColor: Colors.white,
                                onTap: _leave,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      ),
    );
  }
}

class _GroupDockBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? background;
  final Color? iconColor;

  const _GroupDockBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.background,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background ?? Colors.white.withValues(alpha: 0.12),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 21, color: iconColor ?? Colors.white),
          ),
        ),
      ),
    );
  }
}
