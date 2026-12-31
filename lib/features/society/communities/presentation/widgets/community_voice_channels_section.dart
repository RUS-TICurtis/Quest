import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/stage/data/stage_models.dart';
import 'package:quest/features/interaction/stage/data/stage_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Checks whether the signed-in user is an `owner`, `admin`, or `moderator`
/// of [communityId] in `public.community_members`.
final canManageCommunityVoiceProvider =
    FutureProvider.family<bool, String>((ref, communityId) async {
  final userId = ref.watch(authProvider).user?.id;
  if (userId == null || userId.isEmpty) return false;
  try {
    final row = await Supabase.instance.client
        .from('community_members')
        .select('role')
        .eq('community_id', communityId)
        .eq('user_id', userId)
        .maybeSingle();
    final role = row?['role']?.toString();
    return role == 'owner' || role == 'admin' || role == 'moderator';
  } catch (_) {
    return false;
  }
});

/// Anti-card edge-to-edge Discord/Slack-style persistent Voice Channels list
/// scoped to a Community (`stage_rooms` where `kind = 'community_voice'`).
class CommunityVoiceChannelsSection extends ConsumerWidget {
  final String communityId;
  final String communityName;
  final bool isJoined;
  final bool? canManageOverride;

  const CommunityVoiceChannelsSection({
    super.key,
    required this.communityId,
    required this.communityName,
    required this.isJoined,
    this.canManageOverride,
  });

  static const IconData _volumeIcon = LucideIcons.volume2;
  static const IconData _plusIcon = LucideIcons.plus;

  Future<void> _showCreateChannelDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Voice Channel'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            hintText: 'e.g., Lounge, Study Hall',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;

    final user = ref.read(authProvider).user;
    final profile = ref.read(userProvider).value;
    if (user == null) return;

    await ref.read(stageRepositoryProvider).createStage(
          title: name,
          topic: '',
          communityName: communityName,
          communityId: communityId,
          kind: StageRoomKind.communityVoice,
          host: StageSpeaker(
            id: user.id,
            name: profile?.name ?? 'Admin',
            role: 'Host',
            stageRole: StageRole.host,
            avatar: profile?.avatarUrl ?? '',
            isMuted: true,
          ),
        );
    ref.invalidate(communityVoiceChannelsProvider(communityId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final canManage = canManageOverride ??
        (ref.watch(canManageCommunityVoiceProvider(communityId)).value ??
            false);
    final asyncChannels =
        ref.watch(communityVoiceChannelsProvider(communityId));

    return asyncChannels.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (channels) {
        if (channels.isEmpty && !canManage) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'VOICE CHANNELS',
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  if (canManage)
                    IconButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        _showCreateChannelDialog(context, ref);
                      },
                      tooltip: 'New voice channel',
                      icon: Icon(_plusIcon, size: 18, color: colors.textMuted),
                    ),
                ],
              ),
            ),
            for (final ch in channels) ...[
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                leading: Icon(
                  _volumeIcon,
                  size: 18,
                  color: ch.participantCount > 0
                      ? AppColors.emerald
                      : colors.textMuted,
                ),
                title: Text(
                  ch.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: ch.participantCount > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.emerald.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${ch.participantCount}',
                          style: const TextStyle(
                            color: AppColors.emerald,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      )
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (!isJoined) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Join this community to enter voice.'),
                      ),
                    );
                    return;
                  }
                  context.push('/stage/${ch.stageId}');
                },
              ),
              const Divider(height: 0.5, thickness: 0.5, indent: 48),
            ],
          ],
        );
      },
    );
  }
}
