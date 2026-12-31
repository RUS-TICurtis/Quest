import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/explore/data/game_session_models.dart';
import 'package:quest/features/interaction/explore/data/game_session_provider.dart';
import 'package:quest/features/interaction/explore/presentation/games/online_game_invite_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared live session banner for all 8 multiplayer mini-games.
/// - In solo/local mode: offers a 1-tap `Invite` pill to launch into a DM or Group Chat.
/// - In a live `game_sessions` sub-room: shows stacked participant avatars,
///   spectator status, and an opt-in room Voice/Video Call button.
class GameSessionHeaderBar extends ConsumerStatefulWidget {
  final String? sessionId;
  final String gameTitle;
  final String gameSlug;
  final String? peerName;
  final bool isSpectator;

  const GameSessionHeaderBar({
    super.key,
    required this.sessionId,
    required this.gameTitle,
    required this.gameSlug,
    this.peerName,
    this.isSpectator = false,
  });

  @override
  ConsumerState<GameSessionHeaderBar> createState() =>
      _GameSessionHeaderBarState();
}

class _GameSessionHeaderBarState extends ConsumerState<GameSessionHeaderBar> {
  bool _startingCall = false;

  Future<void> _handleCallTap(GameSession session) async {
    if (_startingCall) return;
    HapticFeedback.mediumImpact();
    final repo = ref.read(gameSessionRepositoryProvider);

    if (session.hasActiveCall) {
      unawaited(
        repo.setCallPresence(
          sessionId: session.id,
          callId: session.activeCallId,
          inCall: true,
        ),
      );
      if (mounted) {
        context.push('/call/${session.activeCallId}');
      }
      return;
    }

    final meId = Supabase.instance.client.auth.currentUser?.id;
    final peer = session.participants
        .where((p) => p.userId != meId && p.userId.isNotEmpty)
        .firstOrNull;
    if (peer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Waiting for another player to join.')),
      );
      return;
    }

    setState(() => _startingCall = true);
    try {
      final call = await ref.read(callControllerProvider.notifier).startCall(
            calleeId: peer.userId,
            callType: CallType.audio,
          );
      await repo.setCallPresence(
        sessionId: session.id,
        callId: call.id,
        inCall: true,
      );
      if (mounted) {
        context.push('/call/${call.id}');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't start room call. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _startingCall = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sessionId = widget.sessionId;

    if (sessionId == null || sessionId.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
        child: Row(
          children: [
            Text(
              'Local play',
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => OnlineGameInviteSheet.show(
                context,
                gameTitle: widget.gameTitle,
                gameSlug: widget.gameSlug,
              ),
              icon: Icon(LucideIcons.userPlus, size: 15, color: colors.questBlue),
              label: Text(
                'Play with chat',
                style: TextStyle(
                  color: colors.questBlue,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final session = ref.watch(gameSessionProvider(sessionId)).value;
    final participants = session?.participants ?? const <GameSessionParticipant>[];
    final hasCall = session?.hasActiveCall == true;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          if (participants.isNotEmpty) ...[
            SizedBox(
              height: 22,
              width: (participants.take(4).length * 16.0) + 8,
              child: Stack(
                children: [
                  for (var i = 0; i < participants.take(4).length; i++)
                    Positioned(
                      left: i * 16.0,
                      child: AppAvatar(
                        name: participants[i].displayName,
                        avatarUrl: participants[i].avatarUrl,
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
              widget.isSpectator
                  ? 'Spectating · ${participants.length} in room'
                  : session == null
                      ? 'Connecting room…'
                      : '${participants.length} in room',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (session != null)
            TextButton.icon(
              style: TextButton.styleFrom(
                backgroundColor: hasCall
                    ? colors.emerald.withValues(alpha: 0.16)
                    : colors.questBlue.withValues(alpha: 0.12),
                foregroundColor: hasCall ? colors.emerald : colors.questBlue,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              onPressed: _startingCall ? null : () => _handleCallTap(session),
              icon: _startingCall
                  ? SizedBox.square(
                      dimension: 13,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.questBlue,
                      ),
                    )
                  : const Icon(LucideIcons.phone, size: 14),
              label: Text(
                hasCall ? 'Join Call' : 'Call',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
