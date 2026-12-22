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
class OnlineGameInviteSheet extends ConsumerStatefulWidget {
  final String gameTitle;
  final String gameSlug;

  const OnlineGameInviteSheet({
    super.key,
    required this.gameTitle,
    this.gameSlug = 'tictactoe',
  });

  @override
  ConsumerState<OnlineGameInviteSheet> createState() =>
      _OnlineGameInviteSheetState();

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
      builder: (_) =>
          OnlineGameInviteSheet(gameTitle: gameTitle, gameSlug: gameSlug),
    );
  }
}

class _OnlineGameInviteSheetState extends ConsumerState<OnlineGameInviteSheet> {
  bool _isSending = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final threads = (ref.watch(chatProvider).value?.threads ?? const [])
        .where(
          (thread) =>
              !thread.isAiGuide &&
              !thread.isChannel &&
              !thread.isGroup &&
              thread.otherUserId != null &&
              thread.otherUserId!.isNotEmpty,
        )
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
                      'Invite to ${widget.gameTitle}',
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
                  'No chats yet. Start a chat to invite someone.',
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
                  itemBuilder: (_, i) {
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
                        thread.isOnline
                            ? 'Online'
                            : thread.isAway
                                ? 'Away'
                                : 'Offline',
                        style: TextStyle(
                          color: thread.isOnline
                              ? colors.questBlue
                              : colors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      trailing: _isSending
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.questBlue,
                              ),
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: colors.questBlue,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Text(
                                'Invite',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                      onTap: _isSending
                          ? null
                          : () async {
                              HapticFeedback.mediumImpact();
                              setState(() => _isSending = true);
                              final navigator = Navigator.of(context);
                              final messenger = ScaffoldMessenger.of(context);
                              try {
                                final result = await Supabase
                                    .instance
                                    .client
                                    .rpc(
                                      'create_game_invite',
                                      params: {
                                        'p_room_id': thread.id,
                                        'p_recipient_id': thread.otherUserId,
                                        'p_game_slug': widget.gameSlug,
                                      },
                                    );
                                if (result is! Map ||
                                    result['invite_id'] == null ||
                                    result['session_id'] == null) {
                                  throw const FormatException(
                                    'The invite was not created.',
                                  );
                                }
                                final inviteId =
                                    result['invite_id'].toString();
                                final sessionId =
                                    result['session_id'].toString();

                                if (!mounted) return;
                                navigator.pop();
                                navigator.push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        widget.gameSlug == 'truth-or-dare'
                                        ? TruthOrDareScreen(
                                            onlineSessionId: sessionId,
                                            inviteId: inviteId,
                                            peerUserId: thread.otherUserId,
                                            peerName: thread.name,
                                          )
                                        : TicTacToeScreen(
                                            onlineSessionId: sessionId,
                                            inviteId: inviteId,
                                            localMark: 'X',
                                            opponentName: thread.name,
                                          ),
                                  ),
                                );
                              } catch (error) {
                                if (mounted) {
                                  setState(() => _isSending = false);
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        "Couldn't send the invite. Try again.",
                                      ),
                                    ),
                                  );
                                }
                              }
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
