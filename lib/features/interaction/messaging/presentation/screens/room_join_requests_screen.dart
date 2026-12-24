import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/core/widgets/flat_section.dart';

/// Admin queue for approving or rejecting pending `chat_join_requests`.
class RoomJoinRequestsScreen extends StatefulWidget {
  final String roomId;

  const RoomJoinRequestsScreen({super.key, required this.roomId});

  @override
  State<RoomJoinRequestsScreen> createState() => _RoomJoinRequestsScreenState();
}

class _RoomJoinRequestsScreenState extends State<RoomJoinRequestsScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    try {
      final res = await _supabase
          .from('chat_join_requests')
          .select('id, user_id, status, requested_at, profiles!user_id(name, username, avatar_url)')
          .eq('room_id', widget.roomId)
          .eq('status', 'pending')
          .order('requested_at', ascending: true);
      if (mounted) {
        setState(() {
          _requests = List<Map<String, dynamic>>.from(res);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[RoomJoinRequestsScreen] load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _review(Map<String, dynamic> req, {required bool approve}) async {
    HapticFeedback.selectionClick();
    final requestId = req['id'] as String;
    final userId = req['user_id'] as String;
    try {
      try {
        await _supabase.rpc('review_join_request', params: {
          'p_request_id': requestId,
          'p_approve': approve,
        });
      } catch (_) {
        await _supabase.from('chat_join_requests').update({
          'status': approve ? 'approved' : 'rejected',
          'reviewed_by': _supabase.auth.currentUser?.id,
          'reviewed_at': DateTime.now().toIso8601String(),
        }).eq('id', requestId);

        if (approve) {
          await _supabase.from('chat_participants').upsert({
            'roomId': widget.roomId,
            'userId': userId,
            'role': 'member',
          });
        }
      }
      await _loadRequests();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Action failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.5),
          child: FlatHairlineDivider(),
        ),
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Join Requests',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: colors.questBlue))
          : _requests.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.userCheck,
                          size: 38, color: colors.textMuted),
                      const SizedBox(height: 10),
                      Text(
                        'No pending join requests',
                        style: TextStyle(color: colors.textMuted, fontSize: 14),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  itemCount: _requests.length,
                  separatorBuilder: (_, _) =>
                      const FlatHairlineDivider(indent: 72),
                  itemBuilder: (context, i) {
                    final req = _requests[i];
                    final profile =
                        req['profiles'] as Map<String, dynamic>? ?? const {};
                    final name = profile['name'] as String? ?? 'Quest User';
                    final username = profile['username'] as String? ?? '';

                    return Container(
                      color: colors.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          AppAvatar(
                            name: name,
                            avatarUrl: profile['avatar_url'] as String?,
                            radius: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (username.isNotEmpty)
                                  Text(
                                    '@$username',
                                    style: TextStyle(
                                      color: colors.textMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Reject',
                            icon: Icon(LucideIcons.x, color: colors.crimson),
                            onPressed: () => _review(req, approve: false),
                          ),
                          IconButton(
                            tooltip: 'Approve',
                            icon: const Icon(
                              LucideIcons.check,
                              color: Color(0xFF10B981),
                            ),
                            onPressed: () => _review(req, approve: true),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
