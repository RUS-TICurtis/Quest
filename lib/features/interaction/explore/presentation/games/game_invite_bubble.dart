import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/push_payload.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GameInviteBubble extends StatefulWidget {
  final String inviteId;
  final bool sentByMe;
  final String? peerName;
  final String? time;
  final VoidCallback? onTap;

  const GameInviteBubble({
    super.key,
    required this.inviteId,
    required this.sentByMe,
    this.peerName,
    this.time,
    this.onTap,
  });

  @override
  State<GameInviteBubble> createState() => _GameInviteBubbleState();
}

class _GameInviteBubbleState extends State<GameInviteBubble> {
  RealtimeChannel? _channel;
  Timer? _expiryTimer;
  String _status = 'loading';
  String? _gameSlug;
  String? _sessionId;
  String? _senderId;
  String? _recipientId;
  DateTime? _expiresAt;
  bool _isResponding = false;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadInvite();
    _channel = _client
        .channel('game_invite_${widget.inviteId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'game_invites',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.inviteId,
          ),
          callback: (payload) => _applyInvite(payload.newRecord),
        )
        .subscribe();
  }

  Future<void> _loadInvite() async {
    try {
      final row = await _client
          .from('game_invites')
          .select(
            'status, game_slug, session_id, sender_id, recipient_id, expires_at',
          )
          .eq('id', widget.inviteId)
          .maybeSingle();
      if (!mounted) return;
      if (row == null) {
        setState(() => _status = 'unavailable');
        return;
      }
      _applyInvite(row);
      if (_expiresAt != null && _expiresAt!.isBefore(DateTime.now())) {
        await _expireInvite();
      }
    } catch (error) {
      debugPrint('[GameInviteBubble] Load invite failed: $error');
      if (mounted) setState(() => _status = 'unavailable');
    }
  }

  void _applyInvite(Map<String, dynamic> row) {
    if (!mounted) return;
    final expiry = DateTime.tryParse(row['expires_at']?.toString() ?? '');
    setState(() {
      _status = row['status']?.toString() ?? 'unavailable';
      _gameSlug = row['game_slug']?.toString();
      _sessionId = row['session_id']?.toString();
      _senderId = row['sender_id']?.toString();
      _recipientId = row['recipient_id']?.toString();
      _expiresAt = expiry?.toLocal();
    });
    _expiryTimer?.cancel();
    if (_status == 'pending' && _expiresAt != null) {
      _expiryTimer = Timer.periodic(
        const Duration(minutes: 1),
        (_) {
          if (_expiresAt!.isAfter(DateTime.now())) return;
          _expireInvite();
        },
      );
    }
  }

  Future<void> _expireInvite() async {
    try {
      final result = await _client.rpc(
        'expire_game_invite',
        params: {'p_invite_id': widget.inviteId},
      );
      if (mounted) setState(() => _status = result.toString());
    } catch (error) {
      debugPrint('[GameInviteBubble] Expire invite failed: $error');
    }
  }

  Future<void> _respond(String response) async {
    setState(() => _isResponding = true);
    try {
      final result = await _client.rpc(
        'respond_game_invite',
        params: {'p_invite_id': widget.inviteId, 'p_response': response},
      );
      if (!mounted) return;
      setState(() {
        _status = result.toString();
        _isResponding = false;
      });
      if (result == 'accepted') _openGame();
    } catch (error) {
      debugPrint('[GameInviteBubble] Respond to invite failed: $error');
      if (mounted) {
        setState(() => _isResponding = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't update the invite.")),
        );
      }
    }
  }

  String? _gameRoute() {
    final slug = _gameSlug;
    final sessionId = _sessionId;
    final userId = _client.auth.currentUser?.id;
    if (slug == null ||
        !const {'tictactoe', 'truth-or-dare'}.contains(slug) ||
        sessionId == null ||
        userId == null) {
      return null;
    }
    final isSender = userId == _senderId;
    final peerId = isSender ? _recipientId : _senderId;
    if (peerId == null) return null;
    final peerParam =
        (widget.peerName != null && widget.peerName!.trim().isNotEmpty)
            ? '&peer=${Uri.encodeComponent(widget.peerName!.trim())}'
            : '';
    return '/explore/games/$slug?session=$sessionId'
        '&role=${isSender ? 'X' : 'O'}&peerUid=$peerId&inviteId=${widget.inviteId}$peerParam';
  }

  void _openGame() {
    final route = _gameRoute();
    if (route == null || !PushPayload.isSafeAppRoute(route)) return;
    HapticFeedback.selectionClick();
    context.push(route);
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    final channel = _channel;
    if (channel != null) {
      unawaited(_client.removeChannel(channel));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final meId = _client.auth.currentUser?.id;
    final isRecipient = meId != null && meId == _recipientId;
    final canRespond = isRecipient && _status == 'pending';
    final canOpenAccepted =
        (_status == 'accepted' || (widget.sentByMe && _status == 'pending')) &&
        _gameRoute() != null;
    final isTod = _gameSlug == 'truth-or-dare';
    final accent = isTod ? colors.crimson : colors.questBlue;
    final statusText = switch (_status) {
      'loading' => 'Loading invite…',
      'pending' => widget.sentByMe ? 'Waiting for reply' : 'Game invitation',
      'accepted' => widget.sentByMe ? 'Accepted' : 'Invite accepted',
      'declined' => 'Declined',
      'completed' => 'Game completed',
      'expired' => 'Invite expired',
      _ => 'Invite unavailable',
    };

    String? expiryLabel;
    if (_status == 'pending' && _expiresAt != null) {
      final remaining = _expiresAt!.difference(DateTime.now());
      if (remaining.inMinutes <= 0) {
        expiryLabel = 'Expiring soon';
      } else if (remaining.inHours < 1) {
        expiryLabel = 'Expires in ${remaining.inMinutes}m';
      } else {
        expiryLabel = 'Expires in ${remaining.inHours.clamp(1, 24)}h';
      }
    }

    return GestureDetector(
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Align(
          alignment:
              widget.sentByMe ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 300),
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
                    Icon(
                      isTod ? LucideIcons.flame : LucideIcons.gamepad2,
                      color: accent,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isTod ? 'Truth or Dare' : 'Tic-Tac-Toe',
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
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
              Text(statusText, style: TextStyle(color: colors.textMuted)),
              if (expiryLabel != null) ...[
                const SizedBox(height: 3),
                Text(
                  expiryLabel,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 11,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
          if (canRespond || canOpenAccepted) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (canRespond) ...[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isResponding ? null : () => _respond('declined'),
                      child: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        minimumSize: const Size(0, 40),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isResponding ? null : () => _respond('accepted'),
                      child: _isResponding
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Accept'),
                    ),
                  ),
                ],
                if (canOpenAccepted)
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        minimumSize: const Size(0, 40),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _openGame,
                      child: Text(_status == 'pending' ? 'Open' : 'Play'),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
          ),
        ),
      ),
    );
  }
}
