import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class _ForwardTarget {
  final String id;
  final String title;
  final String subtitle;
  final String? avatarUrl;
  final bool isNewUser;

  const _ForwardTarget({
    required this.id,
    required this.title,
    required this.subtitle,
    this.avatarUrl,
    this.isNewUser = false,
  });
}

/// Modal bottom sheet for forwarding one or more [ChatMessage]s to
/// existing chats/groups/channels or newly searched Quest users.
class ForwardTargetSheet extends ConsumerStatefulWidget {
  final List<ChatMessage> messages;
  final VoidCallback? onForwarded;

  const ForwardTargetSheet({
    super.key,
    required this.messages,
    this.onForwarded,
  });

  static Future<void> show(
    BuildContext context, {
    required List<ChatMessage> messages,
    VoidCallback? onForwarded,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ForwardTargetSheet(
        messages: messages,
        onForwarded: onForwarded,
      ),
    );
  }

  @override
  ConsumerState<ForwardTargetSheet> createState() => _ForwardTargetSheetState();
}

class _ForwardTargetSheetState extends ConsumerState<ForwardTargetSheet> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedIds = {};
  final Map<String, _ForwardTarget> _selectedTargets = {};
  List<_ForwardTarget> _remoteUsers = [];
  bool _isSearchingRemote = false;
  bool _isSending = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    setState(() {});
    _debounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _remoteUsers = [];
        _isSearchingRemote = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 280), () => _searchUsers(trimmed));
  }

  Future<void> _searchUsers(String query) async {
    setState(() => _isSearchingRemote = true);
    try {
      final client = Supabase.instance.client;
      final currentId = client.auth.currentUser?.id;
      final rows = await client
          .from('profiles')
          .select('id, name, username, avatar_url')
          .or('name.ilike.%$query%,username.ilike.%$query%')
          .limit(15);

      if (!mounted) return;
      final results = <_ForwardTarget>[];
      for (final row in (rows as List)) {
        final uid = row['id']?.toString() ?? '';
        if (uid.isEmpty || uid == currentId) continue;
        final fullName = row['name']?.toString() ?? '';
        final username = row['username']?.toString() ?? '';
        results.add(_ForwardTarget(
          id: 'user:$uid',
          title: fullName.isNotEmpty ? fullName : (username.isNotEmpty ? username : 'Quest User'),
          subtitle: username.isNotEmpty ? '@$username' : 'Quest member',
          avatarUrl: row['avatar_url']?.toString(),
          isNewUser: true,
        ));
      }
      setState(() {
        _remoteUsers = results;
        _isSearchingRemote = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isSearchingRemote = false);
    }
  }

  void _toggleTarget(_ForwardTarget target) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedIds.contains(target.id)) {
        _selectedIds.remove(target.id);
        _selectedTargets.remove(target.id);
      } else {
        _selectedIds.add(target.id);
        _selectedTargets[target.id] = target;
      }
    });
  }

  Future<void> _forwardMessages() async {
    if (_selectedTargets.isEmpty || _isSending) return;
    setState(() => _isSending = true);
    HapticFeedback.mediumImpact();

    final notifier = ref.read(chatProvider.notifier);
    int sentChats = 0;

    for (final target in _selectedTargets.values) {
      String roomId = target.id;
      if (target.isNewUser && target.id.startsWith('user:')) {
        final uid = target.id.substring(5);
        roomId = await notifier.getOrCreateRoomForUser(uid);
      }
      if (roomId.isEmpty) continue;

      for (final msg in widget.messages) {
        await notifier.sendMessage(
          threadId: roomId,
          text: msg.text,
          type: msg.type,
          voiceDurationSeconds: msg.voiceDurationSeconds,
          audioDuration: msg.audioDuration,
          waveform: msg.waveform,
          linkTitle: msg.linkTitle,
          linkSubtitle: msg.linkSubtitle,
          linkTargetRoute: msg.linkTargetRoute,
          mediaUrl: msg.mediaUrl,
          fileName: msg.fileName,
          fileSize: msg.fileSize,
          pollData: msg.pollData,
        );
      }
      sentChats++;
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onForwarded?.call();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Forwarded ${widget.messages.length} message${widget.messages.length == 1 ? '' : 's'} to $sentChats chat${sentChats == 1 ? '' : 's'}',
        ),
        backgroundColor: context.colors.emerald,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final threads = ref.watch(chatProvider).asData?.value.threads ?? [];
    final query = _searchController.text.trim().toLowerCase();

    final existingTargets = threads
        .where((t) => !t.isAiCoach)
        .where((t) => query.isEmpty || t.title.toLowerCase().contains(query))
        .map((t) => _ForwardTarget(
              id: t.id,
              title: t.title,
              subtitle: t.isChannel
                  ? 'Channel'
                  : (t.isGroup ? 'Group' : (t.userHandle ?? 'Direct message')),
              avatarUrl: t.avatarUrl,
            ))
        .toList();

    final existingOtherIds = threads.map((t) => t.otherUserId).whereType<String>().toSet();
    final filteredRemote = _remoteUsers.where((u) {
      final rawId = u.id.replaceFirst('user:', '');
      return !existingOtherIds.contains(rawId);
    }).toList();

    final allTargets = [...existingTargets, ...filteredRemote];

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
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
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
            child: Row(
              children: [
                Text(
                  'Forward to...',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Close',
                  icon: Icon(LucideIcons.x, color: colors.textSecondary, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchController,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(color: colors.textPrimary, fontSize: 15),
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search chats or Quest people...',
                hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                prefixIcon: Icon(LucideIcons.search, color: colors.textMuted, size: 18),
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
          const SizedBox(height: 10),
          Expanded(
            child: _isSearchingRemote && allTargets.isEmpty
                ? Center(child: CircularProgressIndicator(color: colors.questBlue))
                : allTargets.isEmpty
                    ? Center(
                        child: Text(
                          'No matching chats or users found',
                          style: TextStyle(color: colors.textMuted, fontSize: 14),
                        ),
                      )
                    : ListView.builder(
                        itemCount: allTargets.length,
                        itemBuilder: (context, index) {
                          final target = allTargets[index];
                          final isSelected = _selectedIds.contains(target.id);
                          return ListTile(
                            onTap: () => _toggleTarget(target),
                            leading: AppAvatar(
                              name: target.title,
                              avatarUrl: target.avatarUrl,
                              radius: 22,
                            ),
                            title: Text(
                              target.title,
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            subtitle: Text(
                              target.subtitle,
                              style: TextStyle(color: colors.textMuted, fontSize: 12),
                            ),
                            trailing: Icon(
                              isSelected ? LucideIcons.circleCheck : LucideIcons.circle,
                              color: isSelected ? colors.questBlue : colors.textMuted,
                              size: 22,
                            ),
                          );
                        },
                      ),
          ),
          if (_selectedIds.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _isSending ? null : _forwardMessages,
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.questBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(LucideIcons.forward, size: 18),
                    label: Text(
                      'Forward to ${_selectedIds.length} chat${_selectedIds.length == 1 ? '' : 's'}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
