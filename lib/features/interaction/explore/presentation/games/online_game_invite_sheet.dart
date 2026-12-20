import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/truth_or_dare_screen.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Bottom sheet allowing the user to pick a friend from their active chats
/// and send an instant online mini-game invite link.
class OnlineGameInviteSheet extends ConsumerWidget {
  final String gameTitle;
  final String gameSlug;

  const OnlineGameInviteSheet({
    super.key,
    required this.gameTitle,
    this.gameSlug = 'tictactoe',
  });

  static Future<void> show(
    BuildContext context, {
    required String gameTitle,
    String gameSlug = 'tictactoe',
  }) {
    HapticFeedback.selectionClick();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => OnlineGameInviteSheet(
        gameTitle: gameTitle,
        gameSlug: gameSlug,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final threads = (ref.watch(chatProvider).value?.threads ?? const [])
        .where((t) => !t.isAiGuide && !t.isChannel)
        .toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.65,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.border),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: Row(
                children: [
                  Icon(LucideIcons.gamepad2, color: colors.questBlue, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Invite Friend to $gameTitle',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.border),
            if (threads.isEmpty)
              Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  'Start a chat with a friend first to challenge them online.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textMuted, fontSize: 13.5),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: threads.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    indent: 68,
                    color: colors.border.withValues(alpha: 0.45),
                  ),
                  itemBuilder: (ctx, i) {
                    final thread = threads[i];
                    return ListTile(
                      leading: AppAvatar(
                        name: thread.name,
                        avatarUrl: thread.avatarUrl,
                        radius: 20,
                      ),
                      title: Text(
                        thread.name,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 14.5,
                        ),
                      ),
                      subtitle: Text(
                        thread.isOnline ? 'online' : 'Tap to send invite',
                        style: TextStyle(
                          color: thread.isOnline
                              ? colors.questBlue
                              : colors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colors.questBlue,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text(
                          'Challenge',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      onTap: () async {
                        HapticFeedback.mediumImpact();
                        final uid =
                            Supabase.instance.client.auth.currentUser?.id ??
                                'guest';
                        final sessionId =
                            '${gameSlug}_${uid.substring(0, uid.length >= 6 ? 6 : uid.length)}_${DateTime.now().millisecondsSinceEpoch}';
                        final peerUidParam = thread.otherUserId != null
                            ? '&peerUid=${Uri.encodeComponent(thread.otherUserId!)}'
                            : '';
                        final route =
                            '/explore/games/$gameSlug?session=$sessionId&role=O&peer=${Uri.encodeComponent(thread.name)}$peerUidParam';

                        await ref.read(chatProvider.notifier).sendMessage(
                              threadId: thread.id,
                              text:
                                  '🎮 I challenged you to $gameTitle Online! Tap to play.',
                              type: MessageType.linkPreview,
                              linkTitle: '$gameTitle • Online Match',
                              linkSubtitle: 'Tap to join live game session',
                              linkTargetRoute: route,
                            );

                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => gameSlug == 'truth-or-dare'
                                ? TruthOrDareScreen(
                                    onlineSessionId: sessionId,
                                    peerUserId: thread.otherUserId,
                                    peerName: thread.name,
                                  )
                                : TicTacToeScreen(
                                    onlineSessionId: sessionId,
                                    localMark: 'X',
                                    opponentName: thread.name,
                                  ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
