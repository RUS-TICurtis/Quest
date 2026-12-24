import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/models/cached_member_profile.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/identity/profile/presentation/widgets/member_badges_section.dart';
import 'package:quest/features/identity/profile/presentation/widgets/member_profile_header.dart';
import 'package:quest/features/identity/profile/presentation/widgets/member_stats_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MemberProfileScreen extends ConsumerStatefulWidget {
  final String memberId;
  final bool fromChat;

  const MemberProfileScreen({
    super.key,
    required this.memberId,
    this.fromChat = false,
  });

  @override
  ConsumerState<MemberProfileScreen> createState() =>
      _MemberProfileScreenState();
}

class _MemberProfileScreenState extends ConsumerState<MemberProfileScreen> {
  UserState _memberProfile = UserState.initial();
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final localDb = ref.read(localDatabaseProvider);

    final cached = localDb.getCachedProfile(widget.memberId);
    if (cached != null && mounted) {
      setState(() {
        _memberProfile = _fromCached(cached);
        _isLoading = false;
      });
      if (!cached.isStale) return;
    }

    try {
      final data = await Supabase.instance.client
          .from('profiles')
          .select()
          .eq('id', widget.memberId)
          .maybeSingle();

      if (data != null && mounted) {
        final freshProfile = UserState.fromJson(data);
        await localDb.cacheProfile(
          CachedMemberProfile.fromSupabaseJson(data),
        );
        if (mounted) {
          setState(() {
            _memberProfile = freshProfile;
            _isLoading = false;
          });
        }
      } else if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  UserState _fromCached(CachedMemberProfile cached) {
    return UserState.initial().copyWith(
      name: cached.name,
      username: cached.username,
      avatarUrl: cached.avatarUrl,
      bio: cached.bio,
      initials: cached.initials ??
          (cached.name.isNotEmpty ? cached.name[0].toUpperCase() : 'Q'),
      level: cached.level,
      currentXp: cached.currentXp,
      xpToNextLevel: cached.xpToNextLevel,
      streak: cached.streak,
      archetypes: cached.archetypes,
      badges: cached.badges,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (_isLoading && _memberProfile.name.isEmpty) {
      return Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          backgroundColor: colors.background,
          leading: IconButton(
            tooltip: 'Back',
            icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/profile');
              }
            },
          ),
        ),
        body: Center(
          child: CircularProgressIndicator(color: colors.questBlue),
        ),
      );
    }

    final name = _memberProfile.name.isEmpty ? 'Explorer' : _memberProfile.name;

    return Scaffold(
      backgroundColor: colors.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 0,
            pinned: true,
            elevation: 0,
            backgroundColor: colors.background,
            title: Text(
              name,
              style: TextStyle(color: colors.textPrimary),
            ),
            leading: IconButton(
              tooltip: 'Back',
              icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
              onPressed: () {
                HapticFeedback.lightImpact();
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/profile');
                }
              },
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MemberProfileHeader(
                    memberId: widget.memberId,
                    name: name,
                    avatarUrl: _memberProfile.avatarUrl,
                    username: _memberProfile.username,
                    bio: _memberProfile.bio ?? '',
                    level: _memberProfile.level,
                    archetypes: _memberProfile.archetypes,
                    fromChat: widget.fromChat,
                  ),
                  const SizedBox(height: 16),
                  MemberStatsCard(
                    currentXp: _memberProfile.currentXp,
                    streak: _memberProfile.streak,
                    badgeCount: _memberProfile.badges.length,
                  ),
                  const SizedBox(height: 24),
                  MemberBadgesSection(badges: _memberProfile.badges),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
