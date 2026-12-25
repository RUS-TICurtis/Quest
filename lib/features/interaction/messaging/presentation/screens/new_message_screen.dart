import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/new_message/new_message_search_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/new_message/new_message_actions_card.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/new_message/message_yourself_card.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/new_message/contact_item_tile.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/new_message/add_contact_dialog.dart';

class NewMessageScreen extends ConsumerStatefulWidget {
  const NewMessageScreen({super.key});

  @override
  ConsumerState<NewMessageScreen> createState() => _NewMessageScreenState();
}

class _NewMessageScreenState extends ConsumerState<NewMessageScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isLoadingUsers = true;
  bool _sortAlphabetical = false;
  List<Map<String, dynamic>> _questUsers = [];

  static const List<Color> _avatarColors = [
    Color(0xFF2563EB), // Quest Blue
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Gold
    Color(0xFF8B5CF6), // Purple
    Color(0xFFEC4899), // Pink
    Color(0xFF06B6D4), // Cyan
    Color(0xFFEF4444), // Crimson
    Color(0xFFF97316), // Orange
  ];

  @override
  void initState() {
    super.initState();
    _loadQuestUsers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadQuestUsers() async {
    setState(() => _isLoadingUsers = true);
    try {
      final res = await Supabase.instance.client
          .from('profiles')
          .select('id, name, username, avatar_url, bio, "createdAt"')
          .order('name', ascending: true)
          .limit(100);

      final authUserId = Supabase.instance.client.auth.currentUser?.id;
      final currentUsername =
          ref.read(userProvider).value?.username?.trim().toLowerCase();
      if (mounted) {
        setState(() {
          _questUsers = List<Map<String, dynamic>>.from(res).where((u) {
            final uid = u['id'] as String?;
            if (authUserId != null && authUserId.isNotEmpty && uid == authUserId) {
              return false;
            }
            final uname = (u['username'] as String?)?.trim().toLowerCase();
            if (currentUsername != null &&
                currentUsername.isNotEmpty &&
                uname == currentUsername) {
              return false;
            }
            return true;
          }).toList();
          _isLoadingUsers = false;
        });
      }
    } catch (e) {
      debugPrint('[NewMessageScreen] Error loading users: $e');
      if (mounted) {
        setState(() => _isLoadingUsers = false);
      }
    }
  }

  Color _getAvatarColor(String seed) {
    if (seed.isEmpty) return _avatarColors.first;
    final index = seed.codeUnits.fold(0, (sum, c) => sum + c) % _avatarColors.length;
    return _avatarColors[index];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final totalContacts = _questUsers.length;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: () {
            HapticFeedback.lightImpact();
            context.pop();
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'New Message',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '$totalContacts contacts',
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              _sortAlphabetical ? LucideIcons.arrowDownAZ : LucideIcons.arrowUpDown,
              color: colors.textPrimary,
            ),
            tooltip: _sortAlphabetical ? 'Sorted A–Z' : 'Sorted by Recently Joined',
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _sortAlphabetical = !_sortAlphabetical);
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: colors.questBlue,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        elevation: 4,
        onPressed: () => AddContactDialog.show(context),
        child: const Icon(LucideIcons.userPlus, size: 24),
      ),
      body: CustomScrollView(
        slivers: [
          // 1. Search Bar (Telegram-style capsule)
          SliverToBoxAdapter(
            child: NewMessageSearchBar(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              onClear: () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
            ),
          ),

          // 2. Action Inset Card & Personal Space
          if (_searchQuery.isEmpty) ...[
            SliverToBoxAdapter(
              child: NewMessageActionsCard(
                onAddContact: () => AddContactDialog.show(context),
              ),
            ),
            const SliverToBoxAdapter(
              child: MessageYourselfCard(),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                child: Text(
                  _sortAlphabetical
                      ? 'Sorted A–Z'
                      : 'Sorted by recently joined',
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],

          // 3. Contacts List
          _buildContactsList(),
        ],
      ),
    );
  }

  Widget _buildContactsList() {
    final colors = context.colors;
    final query = _searchQuery.toLowerCase();

    // Filter Quest Users
    final filteredUsers = _questUsers.where((u) {
      if (query.isEmpty) return true;
      final name = (u['name'] as String? ?? '').toLowerCase();
      final username = (u['username'] as String? ?? '').toLowerCase();
      return name.contains(query) || username.contains(query);
    }).toList();

    if (_sortAlphabetical) {
      filteredUsers.sort((a, b) {
        final aName = (a['name'] as String? ?? a['username'] as String? ?? '')
            .toLowerCase();
        final bName = (b['name'] as String? ?? b['username'] as String? ?? '')
            .toLowerCase();
        return aName.compareTo(bName);
      });
    } else {
      filteredUsers.sort((a, b) {
        final aCreated = (a['createdAt'] as String?) ?? '';
        final bCreated = (b['createdAt'] as String?) ?? '';
        return bCreated.compareTo(aCreated);
      });
    }

    if (_isLoadingUsers && filteredUsers.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (filteredUsers.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
          child: Center(
            child: Text(
              _searchQuery.isNotEmpty
                  ? 'No contacts match "$_searchQuery"'
                  : 'No contacts found',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textMuted, fontSize: 14),
            ),
          ),
        ),
      );
    }

    final totalCount = filteredUsers.length;

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final user = filteredUsers[index];
          final name = (user['name'] as String?)?.trim() ??
              (user['username'] as String?) ??
              'Explorer';
          return ContactItemTile.forQuestUser(
            context: context,
            user: user,
            avatarBgColor: _getAvatarColor(name),
          );
        },
        childCount: totalCount,
      ),
    );
  }
}
