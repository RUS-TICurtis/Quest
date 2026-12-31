import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/explore/data/game_session_models.dart';
import 'package:quest/features/interaction/explore/data/game_session_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Live-updating chat bubble for a chat-anchored `game_sessions` sub-room.
/// Shows joined player avatars, live status, active call dot, and smart CTAs
/// (`Join`, `Spectate`, `Open`, `Join Call`, `Rematch`).
class GameSessionBubble extends ConsumerStatefulWidget {
  final String sessionId;
  final bool sentByMe;
  final String? peerName;
  final String? time;
  final VoidCallback? onTap;

  /// Optional test-only session override for deterministic widget tests.
  final GameSession? overrideSession;

  const GameSessionBubble({
    super.key,
    required this.sessionId,
    required this.sentByMe,
    this.peerName,
    this.time,
    this.onTap,
    this.overrideSession,
  });

  @override
  ConsumerState<GameSessionBubble> createState() => _GameSessionBubbleState();
}

class _GameSessionBubbleState extends ConsumerState<GameSessionBubble> {
  bool _busy = false;

  Future<void> _enterSession(
    GameSession session, {
    bool preferSpectator = false,
  }) async {
    if (_busy) return;
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      final meId = Supabase.instance.client.auth.currentUser?.id;
      final alreadyIn = session.participantFor(meId) != null;
      if (!alreadyIn) {
        await ref
            .read(gameSessionRepositoryProvider)
            .joinSession(session.id, preferSpectator: preferSpectator);
      }
      if (!mounted) return;
      context.push(
        session.buildRoute(currentUserId: meId, peerName: widget.peerName),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't join game. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rematch(GameSession session) async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    setState(() => _busy = true);
    try {
      final newId = await ref.read(gameSessionRepositoryProvider).createSession(
            roomId: session.roomId,
            gameSlug: session.gameSlug,
          );
      if (newId != null && mounted) {
        final next = GameSession(
          id: newId,
          roomId: session.roomId,
          gameSlug: session.gameSlug,
          mode: session.mode,
          maxPlayers: session.maxPlayers,
          status: GameSessionStatus.waiting,
          hostUserId: Supabase.instance.client.auth.currentUser?.id ?? '',
        );
        context.push(
          next.buildRoute(
            currentUserId: next.hostUserId,
            peerName: widget.peerName,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't start rematch. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final session = widget.overrideSession ??
        ref.watch(gameSessionProvider(widget.sessionId)).value;

    final isTod = session?.gameSlug == 'truth-or-dare';
    final accent = isTod ? colors.crimson : colors.questBlue;
    final title = session?.catalog.title ?? 'Game room';
    final icon = session?.catalog.icon ?? LucideIcons.gamepad2;

    final meId = widget.overrideSession != null
        ? null
        : Supabase.instance.client.auth.currentUser?.id;
    final myParticipant = session?.participantFor(meId);
    final count = session?.participants.length ?? 0;

    final statusLine = switch (session?.status) {
      null => 'Loading room…',
      GameSessionStatus.waiting =>
        count <= 1 ? 'Waiting for players' : '$count in room · Waiting',
      GameSessionStatus.active => '$count in room · Playing',
      GameSessionStatus.finished =>
        session!.resultSummary?.isNotEmpty == true
            ? session.resultSummary!
            : 'Match finished',
      GameSessionStatus.expired => 'Room expired',
    };

    return GestureDetector(
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Align(
          alignment:
              widget.sentByMe ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 304),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: accent.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(icon, color: accent, size: 19),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    if (session?.hasActiveCall == true) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.emerald.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.phone,
                              size: 11,
                              color: colors.emerald,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'Live',
                              style: TextStyle(
                                color: colors.emerald,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (widget.time != null && widget.time!.isNotEmpty)
                      Text(
                        widget.time!,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 11,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (session != null && session.participants.isNotEmpty) ...[
                      SizedBox(
                        height: 22,
                        width: (session.participants.take(4).length * 16.0) + 8,
                        child: Stack(
                          children: [
                            for (var i = 0;
                                i < session.participants.take(4).length;
                                i++)
                              Positioned(
                                left: i * 16.0,
                                child: AppAvatar(
                                  name: session.participants[i].displayName,
                                  avatarUrl: session.participants[i].avatarUrl,
                                  radius: 11,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        statusLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 12.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                if (session != null &&
                    session.status != GameSessionStatus.expired) ...[
                  const SizedBox(height: 12),
                  _buildActions(context, session, myParticipant, accent),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActions(
    BuildContext context,
    GameSession session,
    GameSessionParticipant? me,
    Color accent,
  ) {
    final colors = context.colors;

    if (session.status == GameSessionStatus.finished) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            minimumSize: const Size(0, 40),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: _busy ? null : () => _rematch(session),
          child: const Text('Rematch'),
        ),
      );
    }

    final isJoined = me != null;
    final canJoinAsPlayer = !session.isFullForPlayers;
    final primaryLabel = isJoined
        ? 'Open'
        : canJoinAsPlayer
            ? 'Join'
            : 'Spectate';

    return Row(
      children: [
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              minimumSize: const Size(0, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _busy
                ? null
                : () => _enterSession(
                      session,
                      preferSpectator: !isJoined && !canJoinAsPlayer,
                    ),
            child: _busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(primaryLabel),
          ),
        ),
        if (session.hasActiveCall) ...[
          const SizedBox(width: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.emerald,
              side: BorderSide(color: colors.emerald.withValues(alpha: 0.5)),
              minimumSize: const Size(0, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              context.push('/call/${session.activeCallId}');
            },
            icon: const Icon(LucideIcons.phone, size: 15),
            label: const Text('Call'),
          ),
        ],
      ],
    );
  }
}
