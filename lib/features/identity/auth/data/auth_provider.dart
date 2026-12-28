import 'dart:async';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/audio/stage_audio_service.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/push_device_service.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/features/identity/auth/data/auth_repository.dart';
import 'package:quest/features/identity/profile/data/creator_videos_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/feed/data/feed_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/floating_pip_video_overlay.dart';
import 'package:quest/features/interaction/notifications/data/notifications_provider.dart';
import 'package:quest/features/interaction/stage/data/stage_provider.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/features/society/communities/data/communities_provider.dart';
import 'package:quest/features/society/events/data/events_provider.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Coarse access level derived from the session. Finer roles (organizer,
/// admin…) live in `profiles.role` and are enforced server-side.
enum AccessLevel { unauthenticated, guest, member }

/// What the user intended when tapping "Continue with Google".
enum GoogleIntent { signIn, signUp }

enum GoogleAuthOutcome {
  /// User dismissed the Google chooser.
  cancelled,

  /// Existing Quest account signed in.
  signedIn,

  /// A brand-new Quest account was created (router will send to onboarding).
  createdAccount,

  /// Sign-in intent but no Quest account exists for this Google identity.
  noAccount,

  /// Sign-up intent but a Quest account already exists.
  accountExists,
}

class AuthState {
  final User? user;
  final bool isLoading;

  AuthState({this.user, this.isLoading = true});

  bool get isAuthenticated => user != null;
  bool get isGuest => user?.isAnonymous ?? false;

  AccessLevel get accessLevel {
    if (user == null) return AccessLevel.unauthenticated;
    return isGuest ? AccessLevel.guest : AccessLevel.member;
  }

  AuthState copyWith({User? user, bool? isLoading, bool clearUser = false}) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

// Global provider for the repository
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(Supabase.instance.client);
});

class AuthNotifier extends Notifier<AuthState> {
  late final AuthRepository _repository;

  String? _lastKnownUserId;
  bool _signingOut = false;
  Future<void>? _activeWipeFuture;

  @override
  AuthState build() {
    _repository = ref.watch(authRepositoryProvider);
    _lastKnownUserId = _repository.currentUser?.id;

    final StreamSubscription<User?> sub = _repository.authStateChanges.listen((
      user,
    ) async {
      final newUserId = user?.id;
      if (!_signingOut &&
          _lastKnownUserId != null &&
          _lastKnownUserId != newUserId) {
        await _wipeSessionState();
      }
      _lastKnownUserId = newUserId;

      if (user != null && !user.isAnonymous) {
        _schedulePushSync(user);
      }

      state = user == null
          ? state.copyWith(clearUser: true, isLoading: false)
          : state.copyWith(user: user, isLoading: false);
    });
    ref.onDispose(sub.cancel);

    final initialUser = _repository.currentUser;
    if (initialUser != null && !initialUser.isAnonymous) {
      Future.microtask(() => _schedulePushSync(initialUser));
    }

    return AuthState(user: initialUser, isLoading: false);
  }

  void _schedulePushSync(User user) {
    if (_signingOut || user.isAnonymous) return;
    unawaited(() async {
      try {
        await ref
            .read(pushDeviceServiceProvider)
            .syncForUser(userId: user.id, isGuest: user.isAnonymous);
      } catch (_) {
        // Guarded for offline, unconfigured FCM, or unit tests without LocalStorage override.
      }
    }());
  }

  /// Serialized, idempotent cleanup of all user-scoped runtime, DB, cache, and provider state.
  Future<void> _wipeSessionState() {
    if (_activeWipeFuture != null) return _activeWipeFuture!;
    final future = _performSessionWipe();
    _activeWipeFuture = future;
    future.whenComplete(() {
      if (identical(_activeWipeFuture, future)) {
        _activeWipeFuture = null;
      }
    });
    return future;
  }

  Future<void> _performSessionWipe() async {
    // 1. Tear down active real-time media sessions (Calls, Stage, PiP)
    try {
      await ref.read(callControllerProvider.notifier).endCall();
    } catch (_) {}
    try {
      await ref.read(stageAudioServiceProvider).leaveStage();
    } catch (_) {}
    try {
      PipVideoManager.instance.dismiss(disposeController: true);
    } catch (_) {}

    // 2. Wipe local Drift DB, SharedPreferences user keys, notifications, and in-memory image cache
    try {
      await AppNotificationService().cancelAll();
    } catch (_) {}
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {}
    try {
      await ref.read(localDatabaseProvider).clearUserSessionData();
    } catch (_) {}
    try {
      await ref.read(localStorageServiceProvider).clearProfile();
    } catch (_) {}

    // 3. Invalidate all user-scoped Riverpod providers
    ref.invalidate(userProvider);
    ref.invalidate(chatProvider);
    ref.invalidate(storiesProvider);
    ref.invalidate(creatorVideosProvider);
    ref.invalidate(feedControllerProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(communitiesProvider);
    ref.invalidate(eventsProvider);
    ref.invalidate(radarProvider);
    ref.invalidate(stageProvider);
    ref.invalidate(callControllerProvider);
    ref.invalidate(incomingCallProvider);
  }

  Future<void> _wipeIfSwitchingUser(String? incomingUserId) async {
    if (_lastKnownUserId != null && _lastKnownUserId != incomingUserId) {
      await _wipeSessionState();
    }
    _lastKnownUserId = incomingUserId;
  }

  Future<void> signOut() async {
    _signingOut = true;
    // Unregister push token BEFORE _repository.signOut() invalidates auth.uid().
    try {
      await ref
          .read(pushDeviceServiceProvider)
          .unregisterCurrentDevice()
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Best-effort: offline, unconfigured FCM, or unit tests must never block sign-out.
    }
    try {
      await _repository.signOut();
    } catch (_) {
      // Network failure on remote revoke: local session is still cleared below.
    } finally {
      await _wipeSessionState();
      _lastKnownUserId = null;
      _signingOut = false;
      state = state.copyWith(clearUser: true, isLoading: false);
    }
  }

  /// Permanently deletes the current member account via the `delete-account`
  /// Supabase Edge Function, then wipes local session state and signs out.
  Future<void> deleteAccount() async {
    if (state.accessLevel != AccessLevel.member) {
      throw StateError('Only signed-in members can delete an account.');
    }

    _signingOut = true;
    state = state.copyWith(isLoading: true);
    try {
      try {
        await ref
            .read(pushDeviceServiceProvider)
            .unregisterCurrentDevice()
            .timeout(const Duration(seconds: 4));
      } catch (_) {}

      final response = await Supabase.instance.client.functions
          .invoke('delete-account')
          .timeout(const Duration(seconds: 20));
      if (response.status >= 400) {
        final data = response.data;
        final msg = data is Map && data['error'] != null
            ? data['error'].toString()
            : 'Failed to delete account (HTTP ${response.status})';
        throw Exception(msg);
      }

      try {
        await _repository.signOut();
      } catch (_) {}
      await _wipeSessionState();
      _lastKnownUserId = null;
      state = state.copyWith(clearUser: true, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false);
      rethrow;
    } finally {
      _signingOut = false;
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    state = state.copyWith(isLoading: true);
    try {
      final user = await _repository.signInWithEmail(email, password);
      await _wipeIfSwitchingUser(user?.id);
      if (user != null) {
        _schedulePushSync(user);
      }
      state = state.copyWith(user: user, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  Future<AuthResponse> signUpWithEmail(
    String email,
    String password,
    String name,
  ) async {
    state = state.copyWith(isLoading: true);
    try {
      final response = await _repository.signUpWithEmail(email, password, name);
      if (response.session != null) {
        await _wipeIfSwitchingUser(response.user?.id);
        if (response.user != null) {
          _schedulePushSync(response.user!);
        }
        state = state.copyWith(user: response.user, isLoading: false);
      } else {
        state = state.copyWith(isLoading: false);
      }
      return response;
    } catch (e) {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  /// Google authentication with explicit product intent.
  ///
  /// Enforces [GoogleIntent.signIn] (rejects accounts with no Quest profile)
  /// and [GoogleIntent.signUp] (rejects already-existing Quest accounts).
  Future<GoogleAuthOutcome> continueWithGoogle(GoogleIntent intent) async {
    state = state.copyWith(isLoading: true);
    try {
      final response = await _repository.signInWithGoogleNative();
      final user = response?.user;
      if (user == null) {
        state = state.copyWith(isLoading: false);
        return GoogleAuthOutcome.cancelled;
      }

      final hasProfile = await _repository.hasCompletedProfile(user.id);

      if (intent == GoogleIntent.signIn && !hasProfile) {
        _signingOut = true;
        try {
          await _repository.signOut();
        } catch (_) {}
        _signingOut = false;
        state = state.copyWith(clearUser: true, isLoading: false);
        return GoogleAuthOutcome.noAccount;
      }

      if (intent == GoogleIntent.signUp && hasProfile) {
        _signingOut = true;
        try {
          await _repository.signOut();
        } catch (_) {}
        _signingOut = false;
        state = state.copyWith(clearUser: true, isLoading: false);
        return GoogleAuthOutcome.accountExists;
      }

      await _wipeIfSwitchingUser(user.id);
      _schedulePushSync(user);
      state = state.copyWith(user: user, isLoading: false);

      return hasProfile
          ? GoogleAuthOutcome.signedIn
          : GoogleAuthOutcome.createdAccount;
    } catch (e) {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  Future<AuthResponse> signInAnonymously() async {
    state = state.copyWith(isLoading: true);
    try {
      final response = await _repository.signInAnonymously();
      await _wipeIfSwitchingUser(response.user?.id);
      if (response.user != null) {
        state = state.copyWith(user: response.user, isLoading: false);
      } else {
        state = state.copyWith(isLoading: false);
      }
      return response;
    } catch (e) {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(() {
  return AuthNotifier();
});
