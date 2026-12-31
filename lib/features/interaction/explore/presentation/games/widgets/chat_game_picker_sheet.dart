import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/data/game_session_models.dart';
import 'package:quest/features/interaction/explore/data/game_session_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Compact game picker launched from a chat room's attachment sheet.
/// Starts a `game_sessions` sub-room anchored to [roomId] (DM or Group Chat).
class ChatGamePickerSheet extends ConsumerStatefulWidget {
  final String roomId;
  final String? peerName;

  const ChatGamePickerSheet({
    super.key,
    required this.roomId,
    this.peerName,
  });

  static Future<void> show(
    BuildContext context, {
    required String roomId,
    String? peerName,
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
            child: ChatGamePickerSheet(roomId: roomId, peerName: peerName),
          ),
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ChatGamePickerSheet(roomId: roomId, peerName: peerName),
    );
  }

  @override
  ConsumerState<ChatGamePickerSheet> createState() =>
      _ChatGamePickerSheetState();
}

class _ChatGamePickerSheetState extends ConsumerState<ChatGamePickerSheet> {
  String? _startingSlug;

  Future<void> _startGame(GameCatalogEntry game) async {
    if (_startingSlug != null) return;
    HapticFeedback.mediumImpact();
    setState(() => _startingSlug = game.slug);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final sessionId =
          await ref.read(gameSessionRepositoryProvider).createSession(
                roomId: widget.roomId,
                gameSlug: game.slug,
              );
      if (!mounted) return;
      if (sessionId == null) {
        throw const FormatException('Session not created');
      }
      Navigator.of(context).pop();
      final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
      final session = GameSession(
        id: sessionId,
        roomId: widget.roomId,
        gameSlug: game.slug,
        mode: game.mode,
        maxPlayers: game.maxPlayers,
        status: GameSessionStatus.waiting,
        hostUserId: uid,
      );
      router.push(
        session.buildRoute(currentUserId: uid, peerName: widget.peerName),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _startingSlug = null);
        messenger.showSnackBar(
          const SnackBar(content: Text("Couldn't start game. Try again.")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    final games = GameCatalogEntry.all;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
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
                  Icon(LucideIcons.gamepad2, color: colors.questBlue, size: 20),
                  const SizedBox(width: 10),
                  Text(
                    'Play in this chat',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.border),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: games.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  indent: 68,
                  color: colors.border.withValues(alpha: 0.45),
                ),
                itemBuilder: (_, i) {
                  final game = games[i];
                  final isStarting = _startingSlug == game.slug;
                  final accent = game.slug == 'truth-or-dare'
                      ? colors.crimson
                      : colors.questBlue;
                  final enabled =
                      game.liveMultiplayerReady && _startingSlug == null;

                  return ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(game.icon, color: accent, size: 20),
                    ),
                    title: Text(
                      game.title,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    subtitle: Text(
                      game.subtitle,
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                    trailing: isStarting
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: accent,
                            ),
                          )
                        : game.liveMultiplayerReady
                            ? Icon(
                                LucideIcons.chevronRight,
                                size: 18,
                                color: colors.textMuted,
                              )
                            : Text(
                                'Soon',
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                    onTap: enabled ? () => _startGame(game) : null,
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
