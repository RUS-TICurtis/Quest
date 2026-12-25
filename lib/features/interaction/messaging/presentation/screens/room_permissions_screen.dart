import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/messaging/domain/chat_permissions.dart';

/// Admin screen to configure a room's `default_member_permissions` bitmask,
/// slow mode, auto-delete timer, history visibility, and protection toggles.
class RoomPermissionsScreen extends StatefulWidget {
  final String roomId;

  const RoomPermissionsScreen({super.key, required this.roomId});

  @override
  State<RoomPermissionsScreen> createState() => _RoomPermissionsScreenState();
}

class _RoomPermissionsScreenState extends State<RoomPermissionsScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  bool _isSaving = false;

  int _permissions = ChatPermission.defaultMemberMask;
  int _slowModeSeconds = 0;
  int? _autoDeleteSeconds;
  bool _historyVisible = true;
  bool _requireApproval = false;
  bool _restrictSaving = false;
  bool _isForum = false;
  bool _isChannel = false;
  bool _isPublic = false;
  final TextEditingController _handleController = TextEditingController();

  static const _slowModeOptions = <int, String>{
    0: 'Off',
    10: '10s',
    30: '30s',
    60: '1m',
    300: '5m',
    900: '15m',
    3600: '1h',
  };

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _handleController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final row = await _supabase
          .from('chat_rooms')
          .select(
            'room_type, is_public, handle, default_member_permissions, slow_mode_seconds, '
            'auto_delete_seconds, history_visible_to_new_members, '
            'require_admin_approval, restrict_saving_content',
          )
          .eq('id', widget.roomId)
          .single();

      if (!mounted) return;
      final roomType = row['room_type'] as String?;
      setState(() {
        _isChannel = roomType == 'channel';
        _isForum = roomType == 'forum';
        _isPublic = row['is_public'] as bool? ?? false;
        _handleController.text = (row['handle'] as String? ?? '').trim();
        _permissions = (row['default_member_permissions'] as num?)?.toInt() ??
            ChatPermission.defaultMemberMask;
        _slowModeSeconds = (row['slow_mode_seconds'] as num?)?.toInt() ?? 0;
        _autoDeleteSeconds = (row['auto_delete_seconds'] as num?)?.toInt();
        _historyVisible = row['history_visible_to_new_members'] as bool? ?? true;
        _requireApproval = row['require_admin_approval'] as bool? ?? false;
        _restrictSaving = row['restrict_saving_content'] as bool? ?? false;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('[RoomPermissionsScreen] load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);
    try {
      final cleanHandle =
          _handleController.text.trim().toLowerCase().replaceFirst('@', '');
      final nextRoomType = _isChannel
          ? 'channel'
          : (_isForum ? 'forum' : 'group');
      await _supabase.from('chat_rooms').update({
        'room_type': nextRoomType,
        'is_public': _isPublic,
        'handle': _isPublic && cleanHandle.isNotEmpty ? cleanHandle : null,
        'default_member_permissions': _permissions,
        'slow_mode_seconds': _slowModeSeconds,
        'auto_delete_seconds': _autoDeleteSeconds,
        'history_visible_to_new_members': _historyVisible,
        'require_admin_approval': _requireApproval,
        'restrict_saving_content': _restrictSaving,
      }).eq('id', widget.roomId);

      if (_isForum) {
        final existing = await _supabase
            .from('chat_topics')
            .select('id')
            .eq('room_id', widget.roomId)
            .limit(1);
        if ((existing as List).isEmpty) {
          await _supabase.from('chat_topics').insert({
            'room_id': widget.roomId,
            'creator_id': _supabase.auth.currentUser?.id,
            'title': 'General',
            'icon_emoji': '#',
            'is_pinned': true,
            'is_general': true,
          });
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permissions saved')),
        );
        context.pop();
      }
    } catch (e) {
      debugPrint('[RoomPermissionsScreen] save error: $e');
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save: $e')),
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
          'Permissions & Governance',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            TextButton(
              onPressed: _isLoading ? null : _saveSettings,
              child: Text(
                'Save',
                style: TextStyle(
                  color: colors.questBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: colors.questBlue))
          : ListView(
              children: [
                const FlatSectionHeader('Visibility & Invite Links'),
                _card(
                  context,
                  [
                    SwitchListTile.adaptive(
                      activeThumbColor: colors.questBlue,
                      secondary: Icon(
                        _isPublic ? LucideIcons.globe : LucideIcons.lock,
                        color: colors.questBlue,
                        size: 20,
                      ),
                      title: Text(
                        _isPublic ? 'Public' : 'Private',
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        _isPublic
                            ? 'Anyone can find and join using a link or @handle.'
                            : 'Only people with an invite link can join.',
                        style: TextStyle(color: colors.textMuted, fontSize: 12),
                      ),
                      value: _isPublic,
                      onChanged: (v) {
                        HapticFeedback.selectionClick();
                        setState(() => _isPublic = v);
                      },
                    ),
                    if (_isPublic)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: TextField(
                          controller: _handleController,
                          textCapitalization: TextCapitalization.none,
                          autocorrect: false,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Public handle',
                            hintText: 'my_group',
                            prefixText: '@',
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ListTile(
                      leading: Icon(
                        LucideIcons.link,
                        color: colors.questBlue,
                        size: 20,
                      ),
                      title: Text(
                        'Invite Links',
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 14.5,
                        ),
                      ),
                      trailing: Icon(
                        LucideIcons.chevronRight,
                        size: 16,
                        color: colors.textMuted,
                      ),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        context.push(
                          '/connect/room/${widget.roomId}/invite-links',
                        );
                      },
                    ),
                  ],
                ),
                const FlatSectionBand(),
                const FlatSectionHeader('Default Member Rights'),
                _card(
                  context,
                  [
                    _permSwitch('Send messages', ChatPermission.sendText),
                    _permSwitch('Send media & files', ChatPermission.sendMedia),
                    _permSwitch('Send stickers & GIFs', ChatPermission.sendStickersGifs),
                    _permSwitch('Embed link previews', ChatPermission.embedLinks),
                    _permSwitch('Create polls', ChatPermission.sendPolls),
                    _permSwitch('Add members', ChatPermission.addMembers),
                    _permSwitch('Pin messages', ChatPermission.pinMessages),
                    _permSwitch('Manage topics', ChatPermission.manageTopics),
                    _permSwitch('Change room info', ChatPermission.changeInfo),
                  ],
                ),
                const FlatSectionBand(),
                const FlatSectionHeader('Moderation & Policies'),
                _card(
                  context,
                  [
                    SwitchListTile.adaptive(
                      activeThumbColor: colors.questBlue,
                      title: Text('Enable Forum Topics',
                          style: TextStyle(color: colors.textPrimary, fontSize: 14.5)),
                      subtitle: Text('Switch room into multi-thread topic mode',
                          style: TextStyle(color: colors.textMuted, fontSize: 12)),
                      value: _isForum,
                      onChanged: (v) => setState(() => _isForum = v),
                    ),
                    SwitchListTile.adaptive(
                      activeThumbColor: colors.questBlue,
                      title: Text('Chat History for New Members',
                          style: TextStyle(color: colors.textPrimary, fontSize: 14.5)),
                      value: _historyVisible,
                      onChanged: (v) => setState(() => _historyVisible = v),
                    ),
                    SwitchListTile.adaptive(
                      activeThumbColor: colors.questBlue,
                      title: Text('Approve New Members',
                          style: TextStyle(color: colors.textPrimary, fontSize: 14.5)),
                      value: _requireApproval,
                      onChanged: (v) => setState(() => _requireApproval = v),
                    ),
                    SwitchListTile.adaptive(
                      activeThumbColor: colors.questBlue,
                      title: Text('Restrict Saving Content',
                          style: TextStyle(color: colors.textPrimary, fontSize: 14.5)),
                      value: _restrictSaving,
                      onChanged: (v) => setState(() => _restrictSaving = v),
                    ),
                    ListTile(
                      title: Text('Slow Mode',
                          style: TextStyle(color: colors.textPrimary, fontSize: 14.5)),
                      trailing: DropdownButton<int>(
                        dropdownColor: colors.surface,
                        underline: const SizedBox.shrink(),
                        value: _slowModeOptions.containsKey(_slowModeSeconds)
                            ? _slowModeSeconds
                            : 0,
                        style: TextStyle(
                          color: colors.questBlue,
                          fontWeight: FontWeight.w600,
                        ),
                        items: _slowModeOptions.entries
                            .map((e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _slowModeSeconds = v);
                        },
                      ),
                    ),
                    ListTile(
                      title: Text('Auto-Delete Messages',
                          style: TextStyle(color: colors.textPrimary, fontSize: 14.5)),
                      trailing: DropdownButton<int?>(
                        dropdownColor: colors.surface,
                        underline: const SizedBox.shrink(),
                        value: _autoDeleteSeconds,
                        style: TextStyle(
                          color: colors.questBlue,
                          fontWeight: FontWeight.w600,
                        ),
                        items: const [
                          DropdownMenuItem(value: null, child: Text('Off')),
                          DropdownMenuItem(value: 86400, child: Text('24 Hours')),
                          DropdownMenuItem(value: 604800, child: Text('7 Days')),
                          DropdownMenuItem(value: 2592000, child: Text('30 Days')),
                        ],
                        onChanged: (v) => setState(() => _autoDeleteSeconds = v),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _permSwitch(String label, int flag) {
    final colors = context.colors;
    final enabled = ChatPermission.hasPermission(_permissions, flag);
    return SwitchListTile.adaptive(
      dense: true,
      activeThumbColor: colors.questBlue,
      title: Text(
        label,
        style: TextStyle(color: colors.textPrimary, fontSize: 14),
      ),
      value: enabled,
      onChanged: (v) {
        HapticFeedback.selectionClick();
        setState(() {
          _permissions = ChatPermission.togglePermission(_permissions, flag, v);
        });
      },
    );
  }

  Widget _card(BuildContext context, List<Widget> children) {
    return FlatSection(children: children);
  }
}
