import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/domain/chat_permissions.dart';

/// Modal bottom sheet allowing a creator/admin to adjust a member's role,
/// custom admin title, and per-user bitmask allow/deny overrides.
class MemberRoleSheet extends StatefulWidget {
  final String roomId;
  final String userId;
  final String displayName;
  final String currentRole;
  final String? customTitle;
  final int allowPermissions;
  final int denyPermissions;
  final VoidCallback onSaved;

  const MemberRoleSheet({
    super.key,
    required this.roomId,
    required this.userId,
    required this.displayName,
    required this.currentRole,
    this.customTitle,
    this.allowPermissions = 0,
    this.denyPermissions = 0,
    required this.onSaved,
  });

  @override
  State<MemberRoleSheet> createState() => _MemberRoleSheetState();
}

class _MemberRoleSheetState extends State<MemberRoleSheet> {
  late String _role = widget.currentRole;
  late final TextEditingController _titleController =
      TextEditingController(text: widget.customTitle ?? '');
  late int _allow = widget.allowPermissions;
  late int _deny = widget.denyPermissions;
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    HapticFeedback.mediumImpact();
    setState(() => _saving = true);
    try {
      final cleanTitle = _titleController.text.trim().isEmpty
          ? null
          : _titleController.text.trim();
      try {
        await Supabase.instance.client.rpc('update_member_role', params: {
          'p_room_id': widget.roomId,
          'p_target_user_id': widget.userId,
          'p_role': _role,
          'p_custom_title': cleanTitle,
          'p_allow': _allow,
          'p_deny': _deny,
        });
      } catch (_) {
        await Supabase.instance.client
            .from('chat_participants')
            .update({
              'role': _role,
              'custom_admin_title': cleanTitle,
              'allow_permissions': _allow,
              'deny_permissions': _deny,
            })
            .eq('roomId', widget.roomId)
            .eq('userId', widget.userId);
      }
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update role: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.displayName,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _role,
                dropdownColor: colors.surface,
                decoration: InputDecoration(
                  labelText: 'Role',
                  labelStyle: TextStyle(color: colors.textMuted),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 'member', child: Text('Member')),
                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  DropdownMenuItem(value: 'banned', child: Text('Banned')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _role = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _titleController,
                maxLength: 32,
                style: TextStyle(color: colors.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Custom Title (e.g. Moderator)',
                  labelStyle: TextStyle(color: colors.textMuted),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _overrideRow('Allow pin messages', ChatPermission.pinMessages, true),
              _overrideRow('Allow manage topics', ChatPermission.manageTopics, true),
              _overrideRow('Deny send messages', ChatPermission.sendText, false),
              _overrideRow('Deny send media', ChatPermission.sendMedia, false),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.questBlue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Save Changes',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overrideRow(String label, int flag, bool isAllow) {
    final active = isAllow
        ? ChatPermission.hasPermission(_allow, flag)
        : ChatPermission.hasPermission(_deny, flag);
    return SwitchListTile.adaptive(
      dense: true,
      contentPadding: EdgeInsets.zero,
      activeThumbColor: context.colors.questBlue,
      title: Text(
        label,
        style: TextStyle(color: context.colors.textSecondary, fontSize: 13.5),
      ),
      value: active,
      onChanged: (v) {
        setState(() {
          if (isAllow) {
            _allow = ChatPermission.togglePermission(_allow, flag, v);
          } else {
            _deny = ChatPermission.togglePermission(_deny, flag, v);
          }
        });
      },
    );
  }
}
