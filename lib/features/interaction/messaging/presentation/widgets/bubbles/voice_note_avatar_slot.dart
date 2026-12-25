import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Avatar / speed pill / sending-cancel / retry slot for [VoiceNoteBubble].
class VoiceNoteAvatarSlot extends StatelessWidget {
  final bool isMe;
  final bool isSending;
  final bool isSendError;
  final bool needsDownload;
  final bool isPlaying;
  final double playbackSpeed;
  final String? senderName;
  final String? senderAvatarUrl;
  final Color micBadgeColor;
  final VoidCallback onCycleSpeed;
  final VoidCallback? onCancelSend;
  final VoidCallback? onRetrySend;
  final VoidCallback? onStartDownload;

  const VoiceNoteAvatarSlot({
    super.key,
    required this.isMe,
    required this.isSending,
    required this.isSendError,
    this.needsDownload = false,
    required this.isPlaying,
    required this.playbackSpeed,
    required this.senderName,
    required this.senderAvatarUrl,
    required this.micBadgeColor,
    required this.onCycleSpeed,
    this.onCancelSend,
    this.onRetrySend,
    this.onStartDownload,
  });

  @override
  Widget build(BuildContext context) {
    final child = isSending
        ? GestureDetector(
            key: const ValueKey('sending_cancel'),
            onTap: () {
              HapticFeedback.mediumImpact();
              onCancelSend?.call();
            },
            child: SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AppAvatar(
                    name: senderName ?? 'User',
                    avatarUrl: senderAvatarUrl,
                    radius: 21,
                  ),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(
                    width: 42,
                    height: 42,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  ),
                  const Icon(LucideIcons.x, size: 18, color: Colors.white),
                ],
              ),
            ),
          )
        : isSendError
            ? GestureDetector(
                key: const ValueKey('send_retry'),
                onTap: () {
                  HapticFeedback.lightImpact();
                  onRetrySend?.call();
                },
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AppAvatar(
                        name: senderName ?? 'User',
                        avatarUrl: senderAvatarUrl,
                        radius: 21,
                      ),
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const Icon(
                        LucideIcons.rotateCw,
                        size: 18,
                        color: Colors.amberAccent,
                      ),
                    ],
                  ),
                ),
              )
            : needsDownload
                ? GestureDetector(
                    key: const ValueKey('needs_download'),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onStartDownload?.call();
                    },
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AppAvatar(
                            name: senderName ?? 'User',
                            avatarUrl: senderAvatarUrl,
                            radius: 21,
                          ),
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const Icon(
                            LucideIcons.arrowDown,
                            size: 18,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                  )
                : isPlaying
                ? GestureDetector(
                    key: const ValueKey('speed_pill'),
                    onTap: onCycleSpeed,
                    child: Container(
                      width: 44,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${playbackSpeed.toStringAsFixed(playbackSpeed == 1.5 ? 1 : 0)}x',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  )
                : SizedBox(
                    key: const ValueKey('avatar_badge'),
                    width: 44,
                    height: 44,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AppAvatar(
                          name: senderName ?? 'User',
                          avatarUrl: senderAvatarUrl,
                          radius: 21,
                        ),
                        Positioned(
                          right: isMe ? -2 : null,
                          left: isMe ? null : -2,
                          bottom: -2,
                          child: Container(
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(
                              color: isMe
                                  ? context.colors.questBlue
                                  : context.colors.surface,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              LucideIcons.mic,
                              size: 11,
                              color: micBadgeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (c, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: anim, child: c),
      ),
      child: child,
    );
  }
}
