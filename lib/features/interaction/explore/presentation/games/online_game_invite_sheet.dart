import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/explore/data/game_session_models.dart';
import 'package:quest/features/interaction/explore/data/game_session_provider.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/tod_link_parser.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Bottom sheet (mobile) / centered dialog (desktop >= 768px) allowing the user
/// to search chats, paste a Truth or Dare link, and send an online invite.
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
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    if (isDesktop) {
      return showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: OnlineGameInviteSheet(
              gameTitle: gameTitle,
              gameSlug: gameSlug,
            ),
          ),
        ),
      );
    }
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
  final TextEditingController _searchController = TextEditingController();
  String? _sendingRoomId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _tryOpenPastedLink(String raw) {
    if (widget.gameSlug != 'truth-or-dare') return;
    final parsed = parseTruthOrDareLink(raw);
    if (parsed == null || !parsed.hasSession) return;
    final params = <String, String>{};
    if (parsed.inviteId != null && parsed.inviteId!.isNotEmpty) {
      params['inviteId'] = parsed.inviteId!;
    }
    if (parsed.peerUid != null && parsed.peerUid!.isNotEmpty) {
      params['peerUid'] = parsed.peerUid!;
    }
    if (parsed.peerName != null && parsed.peerName!.isNotEmpty) {
      params['peer'] = parsed.peerName!;
    }
    final target = Uri(
      path: '/tod/${parsed.sessionId}',
      queryParameters: params.isEmpty ? null : params,
    ).toString();
    Navigator.of(context).pop();
    context.push(target);
  }

  Future<void> _pasteLink() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty || !mounted) return;
    HapticFeedback.selectionClick();
    _searchController.text = text;
    setState(() {});
    _tryOpenPastedLink(text);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    final query = _searchController.text.trim().toLowerCase();
    final threads = (ref.watch(chatProvider).value?.threads ?? const [])
        .where(
          (thread) =>
              !thread.isAiGuide &&
              !thread.isChannel &&
              (thread.isGroup ||
                  (thread.otherUserId != null &&
                      thread.otherUserId!.isNotEmpty)) &&
              (query.isEmpty || thread.name.toLowerCase().contains(query)),
        )
        .toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.68,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: isDesktop
            ? BorderRadius.circular(18)
            : const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.border),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isDesktop) ...[
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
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
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (v) {
                  setState(() {});
                  _tryOpenPastedLink(v);
                },
                style: TextStyle(color: colors.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: widget.gameSlug == 'truth-or-dare'
                      ? 'Search chats or paste link'
                      : 'Search chats',
                  hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                  prefixIcon: Icon(
                    LucideIcons.search,
                    size: 18,
                    color: colors.textMuted,
                  ),
                  suffixIcon: widget.gameSlug == 'truth-or-dare'
                      ? IconButton(
                          tooltip: 'Paste link',
                          icon: Icon(
                            LucideIcons.clipboardPaste,
                            size: 18,
                            color: colors.questBlue,
                          ),
                          onPressed: _pasteLink,
                        )
                      : null,
                  filled: true,
                  fillColor: colors.background,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: colors.border),
            if (threads.isEmpty)
              Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  query.isEmpty ? 'No chats yet.' : 'No chats found.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textMuted, fontSize: 14),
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
                    final isSendingThis = _sendingRoomId == thread.id;
                    final isAnySending = _sendingRoomId != null;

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
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        thread.isGroup
                            ? 'Group chat'
                            : thread.isOnline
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
                      trailing: isSendingThis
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
                                color: isAnySending
                                    ? colors.questBlue.withValues(alpha: 0.45)
                                    : colors.questBlue,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Text(
                                'Invite',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                      onTap: isAnySending
                          ? null
                          : () async {
                              HapticFeedback.mediumImpact();
                              setState(() => _sendingRoomId = thread.id);
                              final navigator = Navigator.of(context);
                              final router = GoRouter.of(context);
                              final messenger = ScaffoldMessenger.of(context);
                              try {
                                final usesSessionSubroom = thread.isGroup ||
                                    !const {'tictactoe', 'truth-or-dare'}
                                        .contains(widget.gameSlug);
                                if (usesSessionSubroom) {
                                  final sessionId = await ref
                                      .read(gameSessionRepositoryProvider)
                                      .createSession(
                                        roomId: thread.id,
                                        gameSlug: widget.gameSlug,
                                      );
                                  if (sessionId == null) {
                                    throw const FormatException(
                                      'Session not created.',
                                    );
                                  }
                                  if (!mounted) return;
                                  navigator.pop();
                                  final catalog = GameCatalogEntry.bySlug(
                                    widget.gameSlug,
                                  );
                                  final uid = Supabase
                                          .instance.client.auth.currentUser?.id ??
                                      '';
                                  final session = GameSession(
                                    id: sessionId,
                                    roomId: thread.id,
                                    gameSlug: widget.gameSlug,
                                    mode: catalog.mode,
                                    maxPlayers: catalog.maxPlayers,
                                    status: GameSessionStatus.waiting,
                                    hostUserId: uid,
                                  );
                                  router.push(
                                    session.buildRoute(
                                      currentUserId: uid,
                                      peerName: thread.name,
                                    ),
                                  );
                                  return;
                                }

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
                                if (widget.gameSlug == 'truth-or-dare') {
                                  final route = Uri(
                                    path: '/tod/$sessionId',
                                    queryParameters: {
                                      'inviteId': inviteId,
                                      'peerUid': thread.otherUserId ?? '',
                                      'peer': thread.name,
                                    },
                                  ).toString();
                                  router.push(route);
                                } else {
                                  navigator.push(
                                    MaterialPageRoute(
                                      builder: (_) => TicTacToeScreen(
                                        onlineSessionId: sessionId,
                                        inviteId: inviteId,
                                        localMark: 'X',
                                        opponentName: thread.name,
                                      ),
                                    ),
                                  );
                                }
                              } catch (error) {
                                if (mounted) {
                                  setState(() => _sendingRoomId = null);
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
