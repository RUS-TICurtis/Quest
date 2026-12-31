import 'dart:io';
import 'package:flutter/foundation.dart';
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
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/pocket_telemetry_card.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/room_info_shared_tabs.dart';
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
  String? _loadedDmRoomId;
  RoomSharedContent _shared = const RoomSharedContent();
  int _dmTotalMessages = 0;
  int _dmLocalBytes = 0;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadDmTelemetry(String roomId) async {
    if (_loadedDmRoomId == roomId) return;
    _loadedDmRoomId = roomId;
    final localDb = ref.read(localDatabaseProvider);
    final cached = localDb.getMessagesForRoom(roomId);
    int localBytes = 0;
    if (!kIsWeb) {
      for (final m in cached) {
        final p = m.localMediaPath;
        if (p != null && p.isNotEmpty) {
          try {
            final f = File(p);
            if (await f.exists()) localBytes += await f.length();
          } catch (_) {}
        }
      }
    }
    if (mounted) {
      setState(() {
        _shared = RoomSharedContent.categorize(cached);
        _dmTotalMessages = cached.length;
        _dmLocalBytes = localBytes;
      });
    }
    final merged = await RoomSharedContent.loadHybrid(localDb, roomId);
    if (mounted) {
      setState(() {
        _shared = RoomSharedContent.categorize(merged);
        _dmTotalMessages = merged.length;
      });
    }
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
    final dmThread = (ref.watch(chatProvider).value?.threads ?? const <ChatThread>[])
        .where((t) =>
            !t.isGroup && !t.isChannel && t.otherUserId == widget.memberId)
        .firstOrNull;
    if (dmThread != null && _loadedDmRoomId != dmThread.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadDmTelemetry(dmThread.id);
      });
    }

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
            actions: [
              IconButton(
                tooltip: 'Voice call',
                icon: Icon(LucideIcons.phone, color: colors.textPrimary, size: 20),
                onPressed: () => _startDirectCall(CallType.audio, dmThread?.id),
              ),
              IconButton(
                tooltip: 'Video call',
                icon: Icon(LucideIcons.video, color: colors.textPrimary, size: 21),
                onPressed: () => _startDirectCall(CallType.video, dmThread?.id),
              ),
            ],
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
                  if (dmThread != null) ...[
                    const SizedBox(height: 20),
                    PocketTelemetryCard(
                      title: 'Chat Overview',
                      titleIcon: LucideIcons.messageCircle,
                      totalMessages: _dmTotalMessages,
                      shared: _shared,
                      totalLocalBytes: _dmLocalBytes,
                    ),
                    const SizedBox(height: 10),
                    Material(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(14),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: colors.border),
                        ),
                        leading: Icon(
                          LucideIcons.images,
                          color: colors.questBlue,
                          size: 20,
                        ),
                        title: Text(
                          'Shared Media, Files & Links',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${_shared.media.length} media · ${_shared.files.length} files · ${_shared.links.length} links',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: colors.textMuted,
                        ),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          context.push('/connect/room/${dmThread.id}/info');
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _startDirectCall(CallType callType, String? roomId) async {
    HapticFeedback.lightImpact();
    try {
      final session = await ref.read(callControllerProvider.notifier).startCall(
            calleeId: widget.memberId,
            callType: callType,
            roomId: roomId,
          );
      if (mounted) {
        context.push('/call/${session.id}');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }
}
