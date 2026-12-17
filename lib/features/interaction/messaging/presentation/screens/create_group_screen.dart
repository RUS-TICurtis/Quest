import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedUserIds = {};
  final List<Map<String, dynamic>> _selectedUsers = [];

  List<Map<String, dynamic>> _availableUsers = [];
  bool _isLoadingUsers = true;
  bool _isCreating = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoadingUsers = true);
    try {
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      final res = await Supabase.instance.client
          .from('profiles')
          .select('id, name, username, avatar_url, bio')
          .neq('id', currentUserId ?? '')
          .order('name', ascending: true)
          .limit(100);

      if (mounted) {
        setState(() {
          _availableUsers = List<Map<String, dynamic>>.from(res);
          _isLoadingUsers = false;
        });
      }
    } catch (e) {
      debugPrint('[CreateGroupScreen] Error loading users: $e');
      if (mounted) {
        setState(() => _isLoadingUsers = false);
      }
    }
  }

  void _toggleUser(Map<String, dynamic> user) {
    HapticFeedback.selectionClick();
    final id = user['id'] as String;
    setState(() {
      if (_selectedUserIds.contains(id)) {
        _selectedUserIds.remove(id);
        _selectedUsers.removeWhere((u) => u['id'] == id);
      } else {
        _selectedUserIds.add(id);
        _selectedUsers.add(user);
      }
    });
  }

  Future<void> _handleCreateGroup() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a group name'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_selectedUserIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one member'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isCreating = true);
    try {
      final roomId = await ref.read(chatProvider.notifier).createGroupChat(
            name: name,
            memberUserIds: _selectedUserIds.toList(),
          );

      if (mounted) {
        context.pushReplacement('/connect/$roomId');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isCreating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to create group: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final filteredUsers = _availableUsers.where((u) {
      final q = _searchQuery.toLowerCase();
      if (q.isEmpty) return true;
      final name = (u['name'] as String? ?? '').toLowerCase();
      final username = (u['username'] as String? ?? '').toLowerCase();
      return name.contains(q) || username.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'New Group',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              _selectedUserIds.isEmpty
                  ? 'Add members'
                  : '${_selectedUserIds.length} members selected',
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 12,
              ),
            ),
          ],
        ),
        actions: [
          if (_isCreating)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            TextButton(
              onPressed: _handleCreateGroup,
              child: Text(
                'Create',
                style: TextStyle(
                  color: colors.questBlue,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // Group Details Section
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: colors.surface,
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: colors.questBlue.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    LucideIcons.users,
                    color: colors.questBlue,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: TextField(
                    textCapitalization: TextCapitalization.words,
                    controller: _nameController,
                    style: TextStyle(color: colors.textPrimary, fontSize: 16),
                    cursorColor: colors.questBlue,
                    decoration: InputDecoration(
                      hintText: 'Enter group name...',
                      hintStyle: TextStyle(color: colors.textMuted, fontSize: 15),
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 1),

          // Selected Members Horizontal Chips Bar
          if (_selectedUsers.isNotEmpty)
            Container(
              height: 74,
              color: colors.surface,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: _selectedUsers.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final user = _selectedUsers[i];
                  final name = user['name'] as String? ?? 'User';
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        children: [
                          AppAvatar(
                            name: name,
                            avatarUrl: user['avatar_url'] as String?,
                            radius: 18,
                          ),
                          Positioned(
                            right: -2,
                            top: -2,
                            child: GestureDetector(
                              onTap: () => _toggleUser(user),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: Colors.redAccent,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  LucideIcons.x,
                                  size: 10,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      SizedBox(
                        width: 48,
                        child: Text(
                          name.split(' ').first,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 10.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

          // Search Field
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _searchController,
                style: TextStyle(color: colors.textPrimary, fontSize: 14),
                cursorColor: colors.questBlue,
                onChanged: (val) {
                  setState(() => _searchQuery = val.trim());
                },
                decoration: InputDecoration(
                  hintText: 'Search people...',
                  hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
                  prefixIcon: Icon(LucideIcons.search, color: colors.textMuted, size: 18),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
          ),

          // User Checklist
          Expanded(
            child: _isLoadingUsers
                ? Center(
                    child: CircularProgressIndicator(color: colors.questBlue),
                  )
                : filteredUsers.isEmpty
                    ? Center(
                        child: Text(
                          'No users found',
                          style: TextStyle(color: colors.textMuted, fontSize: 14),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filteredUsers.length,
                        separatorBuilder: (_, _) => Divider(
                          color: colors.border.withValues(alpha: 0.5),
                          height: 1,
                          indent: 70,
                        ),
                        itemBuilder: (context, i) {
                          final user = filteredUsers[i];
                          final id = user['id'] as String;
                          final isSelected = _selectedUserIds.contains(id);
                          final name = user['name'] as String? ?? 'User';
                          final username = user['username'] as String? ?? '';

                          return ListTile(
                            onTap: () => _toggleUser(user),
                            leading: AppAvatar(
                              name: name,
                              avatarUrl: user['avatar_url'] as String?,
                              radius: 20,
                            ),
                            title: Text(
                              name,
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '@$username',
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 12.5,
                              ),
                            ),
                            trailing: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSelected
                                    ? colors.questBlue
                                    : Colors.transparent,
                                border: Border.all(
                                  color: isSelected
                                      ? colors.questBlue
                                      : colors.border,
                                  width: 1.5,
                                ),
                              ),
                              child: isSelected
                                  ? const Icon(
                                      LucideIcons.check,
                                      size: 15,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
