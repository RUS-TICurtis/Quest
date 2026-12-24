import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';

/// Admin manager for revocable & expirable `chat_invite_links`.
class RoomInviteLinksScreen extends StatefulWidget {
  final String roomId;

  const RoomInviteLinksScreen({super.key, required this.roomId});

  @override
  State<RoomInviteLinksScreen> createState() => _RoomInviteLinksScreenState();
}

class _RoomInviteLinksScreenState extends State<RoomInviteLinksScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<Map<String, dynamic>> _links = [];

  @override
  void initState() {
    super.initState();
    _loadLinks();
  }

  Future<void> _loadLinks() async {
    try {
      final res = await _supabase
          .from('chat_invite_links')
          .select()
          .eq('room_id', widget.roomId)
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() {
          _links = List<Map<String, dynamic>>.from(res);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[RoomInviteLinksScreen] load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _generateCode() {
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
    final rand = Random.secure();
    final buf = StringBuffer('+');
    for (var i = 0; i < 12; i++) {
      buf.write(chars[rand.nextInt(chars.length)]);
    }
    return buf.toString();
  }

  Future<void> _createLinkDialog() async {
    final labelController = TextEditingController();
    var requireApproval = false;
    final colors = context.colors;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: colors.surface,
          title: Text('New Invite Link',
              style: TextStyle(color: colors.textPrimary)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: labelController,
                style: TextStyle(color: colors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Label (e.g. Twitter Promo)',
                  hintStyle: TextStyle(color: colors.textMuted),
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: colors.questBlue,
                title: Text('Require Admin Approval',
                    style: TextStyle(color: colors.textPrimary, fontSize: 13.5)),
                value: requireApproval,
                onChanged: (v) => setLocal(() => requireApproval = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: colors.questBlue),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    final label = labelController.text.trim();
    labelController.dispose();

    if (confirmed != true) return;
    try {
      await _supabase.from('chat_invite_links').insert({
        'room_id': widget.roomId,
        'creator_id': _supabase.auth.currentUser?.id,
        'invite_code': _generateCode(),
        'label': label.isEmpty ? null : label,
        'requires_approval': requireApproval,
      });
      await _loadLinks();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create link: $e')),
        );
      }
    }
  }

  Future<void> _revokeLink(String id) async {
    HapticFeedback.mediumImpact();
    try {
      await _supabase
          .from('chat_invite_links')
          .update({'is_revoked': true})
          .eq('id', id);
      await _loadLinks();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to revoke link: $e')),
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
          'Invite Links',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        elevation: 0,
        backgroundColor: colors.questBlue,
        onPressed: _createLinkDialog,
        icon: const Icon(LucideIcons.plus, color: Colors.white),
        label: const Text('New Link', style: TextStyle(color: Colors.white)),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: colors.questBlue))
          : _links.isEmpty
              ? Center(
                  child: Text(
                    'No invite links yet',
                    style: TextStyle(color: colors.textMuted, fontSize: 14),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 92),
                  itemCount: _links.length,
                  separatorBuilder: (_, _) =>
                      const FlatHairlineDivider(indent: 16),
                  itemBuilder: (context, i) {
                    final row = _links[i];
                    final id = row['id'] as String;
                    final code = row['invite_code'] as String? ?? '';
                    final link = ChatLinkConfig.inviteLink(code);
                    final label = row['label'] as String? ?? 'Invite Link';
                    final isRevoked = row['is_revoked'] as bool? ?? false;
                    final useCount = (row['use_count'] as num?)?.toInt() ?? 0;
                    final requiresApproval =
                        row['requires_approval'] as bool? ?? false;

                    return Container(
                      color: colors.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    color: isRevoked
                                        ? colors.textMuted
                                        : colors.textPrimary,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    decoration: isRevoked
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ),
                              if (isRevoked)
                                Text(
                                  'Revoked',
                                  style: TextStyle(
                                    color: colors.crimson,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            link,
                            style: TextStyle(
                              color: isRevoked
                                  ? colors.textMuted
                                  : colors.questBlue,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text(
                                '$useCount joins${requiresApproval ? ' · Approval required' : ''}',
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                              const Spacer(),
                              if (!isRevoked) ...[
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(LucideIcons.copy,
                                      size: 16, color: colors.questBlue),
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    Clipboard.setData(ClipboardData(text: link));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text('Invite link copied')),
                                    );
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(LucideIcons.ban,
                                      size: 16, color: colors.crimson),
                                  onPressed: () => _revokeLink(id),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
