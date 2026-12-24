import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:quest/core/media/media_purpose.dart';
import 'package:quest/core/media/media_service_gateway.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/identity/profile/data/pending_avatar_storage.dart';
import 'package:quest/features/identity/profile/data/user_repository.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/widgets/app_avatar.dart';

class QuestItem {
  final String id;
  final String title;
  final int xp;
  final bool isDone;
  final String category; // Personal, Social, Community, Event, Team, Exploration, Growth

  bool get isCompleted => isDone;

  QuestItem({
    required this.id,
    required this.title,
    required this.xp,
    this.isDone = false,
    this.category = 'Personal',
  });

  QuestItem copyWith({String? id, String? title, int? xp, bool? isDone, String? category}) {
    return QuestItem(
      id: id ?? this.id,
      title: title ?? this.title,
      xp: xp ?? this.xp,
      isDone: isDone ?? this.isDone,
      category: category ?? this.category,
    );
  }

  factory QuestItem.fromJson(Map<String, dynamic> json) {
    return QuestItem(
      id: json['id'] as String,
      title: json['title'] as String,
      xp: json['xp'] as int,
      isDone: json['isDone'] as bool? ?? false,
      category: json['category'] as String? ?? 'Personal',
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'title': title, 'xp': xp, 'isDone': isDone, 'category': category};
  }
}

class UserState {
  final String name;
  final String? username;
  final String? avatarUrl;
  final String? bio;
  final String initials;
  final int level;
  final int currentXp;
  final int xpToNextLevel;
  final int streak;
  final List<String> archetypes;
  final List<String> badges;
  final List<QuestItem> dailyQuests;
  final List<String> joinedCommunityIds;
  final List<String> rsvpdEventIds;
  final bool recentlyLeveledUp;
  final String playStyle; // Explore, Participate, Compete, Grow, Create, Everything
  final bool onboardingCompleted;

  UserState({
    required this.name,
    this.username,
    this.avatarUrl,
    this.bio,
    required this.initials,
    required this.level,
    required this.currentXp,
    required this.xpToNextLevel,
    required this.streak,
    required this.archetypes,
    required this.badges,
    required this.dailyQuests,
    required this.joinedCommunityIds,
    required this.rsvpdEventIds,
    this.recentlyLeveledUp = false,
    this.playStyle = 'Everything',
    this.onboardingCompleted = false,
  });

  factory UserState.initial() {
    return UserState(
      name: '',
      username: null,
      avatarUrl: null,
      bio: null,
      initials: '',
      level: 1,
      currentXp: 0,
      xpToNextLevel: 100,
      streak: 0,
      archetypes: [],
      badges: [],
      dailyQuests: [],
      joinedCommunityIds: [],
      rsvpdEventIds: [],
      playStyle: 'Everything',
      onboardingCompleted: false,
    );
  }

  UserState copyWith({
    String? name,
    String? username,
    String? avatarUrl,
    String? bio,
    String? initials,
    int? level,
    int? currentXp,
    int? xpToNextLevel,
    int? streak,
    List<String>? archetypes,
    List<String>? badges,
    List<QuestItem>? dailyQuests,
    List<String>? joinedCommunityIds,
    List<String>? rsvpdEventIds,
    bool? recentlyLeveledUp,
    String? playStyle,
    bool? onboardingCompleted,
  }) {
    return UserState(
      name: name ?? this.name,
      username: username ?? this.username,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      initials: initials ?? this.initials,
      level: level ?? this.level,
      currentXp: currentXp ?? this.currentXp,
      xpToNextLevel: xpToNextLevel ?? this.xpToNextLevel,
      streak: streak ?? this.streak,
      archetypes: archetypes ?? this.archetypes,
      badges: badges ?? this.badges,
      dailyQuests: dailyQuests ?? this.dailyQuests,
      joinedCommunityIds: joinedCommunityIds ?? this.joinedCommunityIds,
      rsvpdEventIds: rsvpdEventIds ?? this.rsvpdEventIds,
      recentlyLeveledUp: recentlyLeveledUp ?? this.recentlyLeveledUp,
      playStyle: playStyle ?? this.playStyle,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    );
  }

  factory UserState.fromJson(Map<String, dynamic> json) {
    final rawAvatar = (json['avatarUrl'] ?? json['avatar_url']) as String?;
    final rawName = (json['name'] ?? json['full_name'] ?? 'Explorer')
        .toString();
    final rawInitials =
        json['initials'] as String? ??
        (rawName.isNotEmpty ? rawName[0].toUpperCase() : 'Q');
    final parsedArchetypes = (json['archetypes'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        <String>[];

    return UserState(
      name: rawName,
      username: json['username'] as String?,
      avatarUrl: rawAvatar,
      bio: json['bio'] as String?,
      initials: rawInitials,
      level: (json['level'] as num?)?.toInt() ?? 1,
      currentXp: (json['currentXp'] as num?)?.toInt() ??
          (json['current_xp'] as num?)?.toInt() ??
          0,
      xpToNextLevel: (json['xpToNextLevel'] as num?)?.toInt() ??
          (json['xp_to_next_level'] as num?)?.toInt() ??
          100,
      streak: (json['streak'] as num?)?.toInt() ?? 0,
      archetypes: parsedArchetypes,
      badges:
          (json['badges'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      dailyQuests:
          (json['dailyQuests'] as List<dynamic>?)
              ?.map((e) => QuestItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      joinedCommunityIds:
          (json['joinedCommunityIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      rsvpdEventIds:
          (json['rsvpdEventIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      recentlyLeveledUp: json['recentlyLeveledUp'] as bool? ?? false,
      playStyle: json['playStyle'] as String? ?? 'Everything',
      onboardingCompleted: ((json['onboardingCompleted'] ?? json['onboarding_completed']) as bool? ?? false) ||
          ((json['username'] as String?)?.trim().isNotEmpty == true) ||
          parsedArchetypes.isNotEmpty ||
          ((json['currentXp'] as num?)?.toInt() ?? 0) > 0 ||
          ((json['level'] as num?)?.toInt() ?? 1) > 1,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'username': username,
      'avatarUrl': avatarUrl,
      'bio': bio,
      'initials': initials,
      'level': level,
      'currentXp': currentXp,
      'xpToNextLevel': xpToNextLevel,
      'streak': streak,
      'archetypes': archetypes,
      'badges': badges,
      'dailyQuests': dailyQuests.map((e) => e.toJson()).toList(),
      'joinedCommunityIds': joinedCommunityIds,
      'rsvpdEventIds': rsvpdEventIds,
      'recentlyLeveledUp': recentlyLeveledUp,
      'playStyle': playStyle,
      'onboarding_completed': onboardingCompleted,
    };
  }
}

class UserNotifier extends AsyncNotifier<UserState> {
  late UserRepository _repository;
  bool _isSyncingAvatar = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  @override
  FutureOr<UserState> build() {
    ref.onDispose(() {
      _connectivitySub?.cancel();
      _connectivitySub = null;
    });
    _repository = ref.watch(userRepositoryProvider);
    // Watch authProvider so the user profile re-fetches when authentication state changes
    final authState = ref.watch(authProvider);
    final userId = authState.user?.id ?? '';

    // Guests have no persisted profile; give them a transient identity so the
    // UI never has to special-case a null profile. Nothing is written for them.
    if (authState.isGuest) {
      return UserState.initial().copyWith(
        name: 'Guest',
        initials: 'G',
        onboardingCompleted: true,
      );
    }

    if (userId.isEmpty) {
      return UserState.initial();
    }

    final localStorage = ref.read(localStorageServiceProvider);
    final cached = localStorage.getProfile();

    // Strictly match cached profile to current userId to prevent account-leakage
    if (cached != null && cached['userId'] == userId) {
      final cachedName = (cached['name'] as String?) ?? 'Explorer';
      final cachedLevel = (cached['level'] as int?) ?? 1;
      var needed = 100;
      for (var i = 1; i < cachedLevel; i++) {
        needed = (needed * 1.25).toInt();
      }
      final cachedAvatar = cached['avatarUrl'] as String? ?? '';
      final cachedUser = UserState.initial().copyWith(
        name: cachedName,
        initials: cachedName.isNotEmpty ? cachedName[0].toUpperCase() : 'Q',
        avatarUrl: cachedAvatar.isEmpty ? null : cachedAvatar,
        username: cached['username'] as String?,
        bio: cached['bio'] as String?,
        currentXp: (cached['xp'] as int?) ?? 0,
        level: cachedLevel,
        xpToNextLevel: needed,
        onboardingCompleted: (cached['onboardingCompleted'] as bool?) ?? true,
      );

      // Return cached user snapshot synchronously so GoRouter can route to /home
      // on the very first frame without buffering on the splash screen.
      unawaited(_refreshUserInBackground(userId, cachedUser));
      if (localStorage.getPendingAvatarPath()?.isNotEmpty ?? false) {
        unawaited(syncPendingAvatar());
      }
      return cachedUser;
    }

    // No cached profile exists yet (first sign-in on device): fetch from server.
    return _fetchInitialUser(userId);
  }

  Future<UserState> _fetchInitialUser(String userId) async {
    final localStorage = ref.read(localStorageServiceProvider);
    try {
      var fresh = await _repository.getUser(userId);
      if (userId.isNotEmpty && fresh.onboardingCompleted) {
        await localStorage.saveProfile(
          userId: userId,
          name: fresh.name,
          avatarUrl: fresh.avatarUrl ?? '',
          xp: fresh.currentXp,
          level: fresh.level,
          username: fresh.username,
          bio: fresh.bio,
          onboardingCompleted: fresh.onboardingCompleted,
        );
      }
      return fresh;
    } catch (_) {
      final cached = localStorage.getProfile();
      if (cached == null || userId.isEmpty) rethrow;
      final cachedName = cached['name'] as String;
      final cachedLevel = (cached['level'] as int?) ?? 1;
      var needed = 100;
      for (var i = 1; i < cachedLevel; i++) {
        needed = (needed * 1.25).toInt();
      }
      final cachedAvatar = cached['avatarUrl'] as String;
      return UserState.initial().copyWith(
        name: cachedName,
        initials: cachedName.isNotEmpty ? cachedName[0].toUpperCase() : 'Q',
        avatarUrl: cachedAvatar.isEmpty ? null : cachedAvatar,
        username: cached['username'] as String?,
        bio: cached['bio'] as String?,
        currentXp: (cached['xp'] as int?) ?? 0,
        level: cachedLevel,
        xpToNextLevel: needed,
        onboardingCompleted: true,
      );
    }
  }

  Future<void> _refreshUserInBackground(String userId, UserState cachedUser) async {
    try {
      var fresh = await _repository.getUser(userId);
      final localStorage = ref.read(localStorageServiceProvider);
      final pendingPath = localStorage.getPendingAvatarPath();
      if (pendingPath != null && pendingPath.isNotEmpty) {
        fresh = fresh.copyWith(avatarUrl: pendingPath);
      }
      if (userId.isNotEmpty && fresh.onboardingCompleted) {
        await localStorage.saveProfile(
          userId: userId,
          name: fresh.name,
          avatarUrl: fresh.avatarUrl ?? '',
          xp: fresh.currentXp,
          level: fresh.level,
          username: fresh.username,
          bio: fresh.bio,
          onboardingCompleted: fresh.onboardingCompleted,
        );
      }
      final oldAvatar = state.value?.avatarUrl;
      state = AsyncData(fresh);
      if (oldAvatar != null &&
          oldAvatar.isNotEmpty &&
          oldAvatar != fresh.avatarUrl) {
        unawaited(AppAvatar.evictAvatarCache(oldAvatar));
      }
      if (pendingPath != null && pendingPath.isNotEmpty) {
        unawaited(syncPendingAvatar());
      }
    } catch (e) {
      debugPrint('[UserProvider] Background sync note (cache retained): $e');
    }
  }

  Future<void> _updateState(UserState newState) async {
    final previous = state.value;
    state = AsyncData(newState);

    try {
      await _repository.updateUser(newState);
    } catch (_) {
      // Roll back the optimistic update so the UI never claims a save the
      // backend rejected, then let the caller present the error.
      if (previous != null) state = AsyncData(previous);
      rethrow;
    }

    if (previous?.avatarUrl != null &&
        previous!.avatarUrl!.isNotEmpty &&
        previous.avatarUrl != newState.avatarUrl) {
      await AppAvatar.evictAvatarCache(previous.avatarUrl);
    }

    final localStorage = ref.read(localStorageServiceProvider);
    final currentUserId = ref.read(authProvider).user?.id;
    await localStorage.saveProfile(
      userId: currentUserId,
      name: newState.name,
      avatarUrl: newState.avatarUrl ?? '',
      xp: newState.currentXp,
      level: newState.level,
      username: newState.username,
      bio: newState.bio,
    );
  }

  Future<void> updateProfile(UserState newState) async {
    await _updateState(newState);
  }

  /// Reflects cropped avatar bytes immediately in local state & disk cache
  /// (even offline), then uploads and syncs to the backend & other users.
  Future<void> updateAvatarBytes(Uint8List bytes) async {
    final current = state.value ?? UserState.initial();
    final localStorage = ref.read(localStorageServiceProvider);
    final currentUserId = ref.read(authProvider).user?.id;
    final previousAvatar = current.avatarUrl;
    final previousPending = localStorage.getPendingAvatarPath();

    final localPath = await savePendingAvatarBytes(bytes);
    if (localPath == null) {
      // Web fallback: upload directly
      final uploadedUrl = await MediaServiceGateway.uploadImageBytes(
        bytes,
        MediaPurpose.profile,
      );
      await _updateState(current.copyWith(avatarUrl: uploadedUrl));
      return;
    }

    await AppAvatar.evictAvatarCache(previousAvatar);
    if (previousPending != null &&
        previousPending.isNotEmpty &&
        previousPending != localPath) {
      await deletePendingAvatarFile(previousPending);
    }

    final optimistic = current.copyWith(avatarUrl: localPath);
    state = AsyncData(optimistic);
    await localStorage.setPendingAvatarPath(localPath);
    await localStorage.saveProfile(
      userId: currentUserId,
      name: optimistic.name,
      avatarUrl: localPath,
      xp: optimistic.currentXp,
      level: optimistic.level,
      username: optimistic.username,
      bio: optimistic.bio,
      onboardingCompleted: optimistic.onboardingCompleted,
    );

    unawaited(syncPendingAvatar());
  }

  /// Uploads any locally queued avatar file to cloud storage and updates the
  /// backend profile so other users see the new avatar once online.
  Future<void> syncPendingAvatar() async {
    if (_isSyncingAvatar) return;
    final localStorage = ref.read(localStorageServiceProvider);
    final pendingPath = localStorage.getPendingAvatarPath();
    if (pendingPath == null || pendingPath.isEmpty) return;

    _isSyncingAvatar = true;
    try {
      final bytes = await readPendingAvatarBytes(pendingPath);
      if (bytes == null || bytes.isEmpty) {
        await localStorage.setPendingAvatarPath(null);
        return;
      }

      final uploadedUrl = await MediaServiceGateway.uploadImageBytes(
        bytes,
        MediaPurpose.profile,
      );
      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        _ensureConnectivityRetry();
        return;
      }

      final latest = state.value ?? UserState.initial();
      final synced = latest.copyWith(avatarUrl: uploadedUrl);
      await _repository.updateUser(synced);

      await localStorage.setPendingAvatarPath(null);
      state = AsyncData(synced);

      final currentUserId = ref.read(authProvider).user?.id;
      await localStorage.saveProfile(
        userId: currentUserId,
        name: synced.name,
        avatarUrl: uploadedUrl,
        xp: synced.currentXp,
        level: synced.level,
        username: synced.username,
        bio: synced.bio,
        onboardingCompleted: synced.onboardingCompleted,
      );

      await AppAvatar.evictAvatarCache(pendingPath);
      await deletePendingAvatarFile(pendingPath);
      await _connectivitySub?.cancel();
      _connectivitySub = null;
    } catch (e) {
      debugPrint('[UserProvider] Pending avatar sync deferred (offline): $e');
      _ensureConnectivityRetry();
    } finally {
      _isSyncingAvatar = false;
    }
  }

  void _ensureConnectivityRetry() {
    if (_connectivitySub != null) return;
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final hasNetwork = results.any((r) => r != ConnectivityResult.none);
      if (hasNetwork) {
        unawaited(syncPendingAvatar());
      }
    });
  }

  Future<void> addXp(int amount) async {
    final currentState = state.value;
    if (currentState == null) return;

    int newXp = currentState.currentXp + amount;
    int currentLevel = currentState.level;
    int needed = currentState.xpToNextLevel;
    bool leveledUp = false;

    while (newXp >= needed) {
      newXp -= needed;
      currentLevel++;
      needed = (needed * 1.25).toInt();
      leveledUp = true;
    }

    await _updateState(
      currentState.copyWith(
        currentXp: newXp,
        level: currentLevel,
        xpToNextLevel: needed,
        recentlyLeveledUp: leveledUp,
      ),
    );
  }

  /// Applies an XP award already committed by the server.
  /// Unlike addXp(), this must not write XP back through the client repository.
  Future<void> applyServerAwardLocally(int amount) async {
    final currentState = state.value;
    if (currentState == null || amount <= 0) return;

    var newXp = currentState.currentXp + amount;
    var currentLevel = currentState.level;
    var needed = currentState.xpToNextLevel;
    var leveledUp = false;

    while (newXp >= needed) {
      newXp -= needed;
      currentLevel++;
      needed = (needed * 1.25).toInt();
      leveledUp = true;
    }

    final updated = currentState.copyWith(
      currentXp: newXp,
      level: currentLevel,
      xpToNextLevel: needed,
      recentlyLeveledUp: leveledUp,
    );
    state = AsyncData(updated);

    final localStorage = ref.read(localStorageServiceProvider);
    final currentUserId = ref.read(authProvider).user?.id;
    await localStorage.saveProfile(
      userId: currentUserId,
      name: updated.name,
      avatarUrl: updated.avatarUrl ?? '',
      xp: updated.currentXp,
      level: updated.level,
      username: updated.username,
      bio: updated.bio,
    );
  }

  Future<void> toggleQuest(String questId) async {
    final currentState = state.value;
    if (currentState == null) return;

    bool xpAdded = false;
    int xpAmount = 0;
    bool xpRemoved = false;

    final updatedQuests = currentState.dailyQuests.map((q) {
      if (q.id == questId) {
        final newDone = !q.isDone;
        if (newDone) {
          xpAdded = true;
          xpAmount = q.xp;
        } else {
          xpRemoved = true;
          xpAmount = q.xp;
        }
        return q.copyWith(isDone: newDone);
      }
      return q;
    }).toList();

    var nextState = currentState.copyWith(dailyQuests: updatedQuests);
    state = AsyncData(nextState);

    if (xpAdded) {
      await addXp(xpAmount);
    } else if (xpRemoved) {
      final decrementedXp = (nextState.currentXp - xpAmount).clamp(
        0,
        nextState.xpToNextLevel,
      );
      await _updateState(nextState.copyWith(currentXp: decrementedXp));
    } else {
      await _updateState(nextState);
    }
  }

  Future<void> toggleJoinCommunity(String communityId) async {
    final currentState = state.value;
    final userId = ref.read(authProvider).user?.id;
    if (currentState == null) return;

    final list = List<String>.from(currentState.joinedCommunityIds);
    final isJoining = !list.contains(communityId);

    if (isJoining) {
      list.add(communityId);
      state = AsyncData(currentState.copyWith(joinedCommunityIds: list));
      if (userId != null && userId.isNotEmpty) {
        try {
          await _repository.joinCommunity(userId, communityId);
          final awarded = await _repository.awardXp(communityId, 'community_join');
          if (awarded > 0) await applyServerAwardLocally(awarded);
        } catch (e) {
          list.remove(communityId);
          state = AsyncData(currentState.copyWith(joinedCommunityIds: list));
          rethrow;
        }
      }
    } else {
      list.remove(communityId);
      state = AsyncData(currentState.copyWith(joinedCommunityIds: list));
      if (userId != null && userId.isNotEmpty) {
        try {
          await _repository.leaveCommunity(userId, communityId);
        } catch (e) {
          list.add(communityId);
          state = AsyncData(currentState.copyWith(joinedCommunityIds: list));
          rethrow;
        }
      }
    }
  }

  Future<void> toggleRsvpEvent(String eventId) async {
    final currentState = state.value;
    final userId = ref.read(authProvider).user?.id;
    if (currentState == null) return;

    final list = List<String>.from(currentState.rsvpdEventIds);
    final isRsvping = !list.contains(eventId);

    if (isRsvping) {
      list.add(eventId);
      state = AsyncData(currentState.copyWith(rsvpdEventIds: list));
      if (userId != null && userId.isNotEmpty) {
        try {
          await _repository.rsvpEvent(userId, eventId);
          final awarded = await _repository.awardXp(eventId, 'event_rsvp');
          if (awarded > 0) await applyServerAwardLocally(awarded);
        } catch (e) {
          list.remove(eventId);
          state = AsyncData(currentState.copyWith(rsvpdEventIds: list));
          rethrow;
        }
      }
    } else {
      list.remove(eventId);
      state = AsyncData(currentState.copyWith(rsvpdEventIds: list));
      if (userId != null && userId.isNotEmpty) {
        try {
          await _repository.cancelRsvpEvent(userId, eventId);
        } catch (e) {
          list.add(eventId);
          state = AsyncData(currentState.copyWith(rsvpdEventIds: list));
          rethrow;
        }
      }
    }
  }

  Future<void> dismissLevelUp() async {
    final currentState = state.value;
    if (currentState == null) return;
    await _updateState(currentState.copyWith(recentlyLeveledUp: false));
  }

  Future<void> updateName(String newName) async {
    final currentState = state.value;
    if (currentState == null) return;

    final split = newName.trim().split(' ');
    String inits = 'Q';
    if (split.isNotEmpty && split.first.isNotEmpty) {
      inits = split.first[0].toUpperCase();
      if (split.length > 1 && split.last.isNotEmpty) {
        inits += split.last[0].toUpperCase();
      }
    }
    await _updateState(currentState.copyWith(name: newName, initials: inits));
  }
}

final userProvider = AsyncNotifierProvider<UserNotifier, UserState>(() {
  return UserNotifier();
});
