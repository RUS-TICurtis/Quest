import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/stage/data/stage_repository.dart';

/// Telegram-style slim live banner displayed at the top of a group chat
/// whenever an active drop-in `group_call` exists for [chatRoomId].
class GroupCallLiveBanner extends ConsumerWidget {
  final String chatRoomId;

  const GroupCallLiveBanner({
    super.key,
    required this.chatRoomId,
  });

  static const IconData _phoneIcon = LucideIcons.phoneCall;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncCall = ref.watch(activeGroupCallForChatProvider(chatRoomId));
    final call = asyncCall.value;
    if (call == null || !call.isActive) return const SizedBox.shrink();

    final count = call.participantCount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.emerald.withValues(alpha: 0.14),
        border: Border(
          bottom: BorderSide(
            color: AppColors.emerald.withValues(alpha: 0.32),
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        children: [
          const Icon(_phoneIcon, size: 16, color: AppColors.emerald),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Group Call',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '$count ${count == 1 ? 'participant' : 'participants'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: () {
              HapticFeedback.mediumImpact();
              context.push('/group-call/$chatRoomId');
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.emerald,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              minimumSize: const Size(0, 32),
            ),
            child: const Text(
              'Join',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
