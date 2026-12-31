import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/router/app_router.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/group/group_call_provider.dart';
import 'package:quest/features/interaction/stage/data/stage_provider.dart';

/// Persistent Warm Satin Glass floating pill mounted globally in QuestApp
/// whenever a Live Stage, Group Call, or Community Voice Channel is minimized.
class ActiveRoomMiniBar extends ConsumerWidget {
  const ActiveRoomMiniBar({super.key});

  static const IconData _micIcon = LucideIcons.mic;
  static const IconData _micOffIcon = LucideIcons.micOff;
  static const IconData _phoneOffIcon = LucideIcons.phoneOff;
  static const IconData _radioIcon = LucideIcons.radio;
  static const IconData _usersIcon = LucideIcons.users;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(activeStageMiniBarProvider) ??
        ref.watch(activeGroupCallMiniBarProvider);
    if (summary == null) return const SizedBox.shrink();

    final router = ref.watch(appRouterProvider);
    final currentLoc = router.routerDelegate.currentConfiguration.uri.path;
    if (currentLoc == summary.route) return const SizedBox.shrink();

    final isGroupCall = summary.kind == StageRoomKind.groupCall;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final icon = isGroupCall ? _usersIcon : _radioIcon;
    final label = switch (summary.kind) {
      StageRoomKind.groupCall => 'Group Call',
      StageRoomKind.communityVoice => 'Voice Channel',
      StageRoomKind.stage => 'Live Stage',
    };

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Material(
          color: Colors.transparent,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (isGroupCall) {
                    ref
                        .read(groupCallProvider(summary.roomId).notifier)
                        .setMinimized(false);
                  } else {
                    ref
                        .read(stageProvider(summary.roomId).notifier)
                        .setMinimized(false);
                  }
                  router.push(summary.route);
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101828).withValues(alpha: 0.84),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: summary.hasActiveSpeaker
                          ? AppColors.emerald.withValues(alpha: 0.55)
                          : Colors.white.withValues(alpha: 0.14),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: summary.hasActiveSpeaker
                              ? AppColors.emerald
                              : AppColors.questBlue,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(icon, size: 16, color: Colors.white70),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              summary.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '$label · ${summary.participantCount}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 11.5,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (summary.canSpeak)
                        IconButton(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            if (isGroupCall) {
                              ref
                                  .read(
                                    groupCallProvider(summary.roomId).notifier,
                                  )
                                  .toggleMic();
                            } else {
                              ref
                                  .read(stageProvider(summary.roomId).notifier)
                                  .toggleMic();
                            }
                          },
                          tooltip: summary.isMuted ? 'Unmute' : 'Mute',
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          icon: Icon(
                            summary.isMuted ? _micOffIcon : _micIcon,
                            size: 18,
                            color: summary.isMuted
                                ? AppColors.coral
                                : Colors.white,
                          ),
                        ),
                      IconButton(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          if (isGroupCall) {
                            ref
                                .read(
                                  groupCallProvider(summary.roomId).notifier,
                                )
                                .leaveCall();
                          } else {
                            ref
                                .read(stageProvider(summary.roomId).notifier)
                                .leaveStage();
                          }
                        },
                        tooltip: 'Leave',
                        constraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                        icon: const Icon(
                          _phoneOffIcon,
                          size: 18,
                          color: AppColors.coral,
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
    );
  }
}
