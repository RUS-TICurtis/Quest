import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/features/identity/auth/data/auth_repository.dart';
import 'package:quest/core/services/push_device_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/home/data/stories_provider.dart';
import 'package:quest/features/identity/profile/data/creator_videos_provider.dart';
import 'package:quest/features/interaction/feed/data/feed_provider.dart';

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

  @override
  AuthState build() {
    _repository = ref.watch(authRepositoryProvider);

    String? lastKnownUserId = _repository.currentUser?.id;

    // Listen to repository auth changes — cancel subscription on dispose.
    // The stream also carries token refreshes and revoked/expired sessions
    // (user == null), which flow straight into the router redirect.
    final StreamSubscription<User?> sub = _repository.authStateChanges.listen((
      user,
    ) async {
      final newUserId = user?.id;
      if (lastKnownUserId != null && lastKnownUserId != newUserId) {
        // Account changed or signed out: wipe all previous account data
        try {
          await ref.read(localDatabaseProvider).clearUserSessionData();
          await ref.read(localStorageServiceProvider).clearProfile();
        } catch (_) {}
        ref.invalidate(userProvider);
        ref.invalidate(chatProvider);
        ref.invalidate(storiesProvider);
        ref.invalidate(creatorVideosProvider);
        ref.invalidate(feedControllerProvider);
      }
      lastKnownUserId = newUserId;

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

    // Supabase restores the persisted session synchronously during
    // Supabase.initialize(), so currentUser is authoritative at this point.
    return AuthState(user: initialUser, isLoading: false);
  }

  bool _signingOut = false;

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
      _signingOut = false;
      // Completely wipe user session data so next account has zero data leakage
      try {
        await ref.read(localDatabaseProvider).clearUserSessionData();
        await ref.read(localStorageServiceProvider).clearProfile();
      } catch (_) {}
      ref.invalidate(userProvider);
      ref.invalidate(chatProvider);
      ref.invalidate(storiesProvider);
      ref.invalidate(creatorVideosProvider);
      ref.invalidate(feedControllerProvider);
      state = state.copyWith(clearUser: true, isLoading: false);
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    state = state.copyWith(isLoading: true);
    try {
      final user = await _repository.signInWithEmail(email, password);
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
  /// The OAuth handshake is shared, but a failed *sign-in* must never silently
  /// become account creation, and a *sign-up* must never duplicate an account.
  ///
  /// Limitation: Supabase creates the `auth.users` row during the handshake, so
  /// a rejected sign-in leaves an orphan auth identity (no profile) until a
  /// server-side cleanup exists. It is signed out immediately.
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
      _schedulePushSync(user);
      state = state.copyWith(user: user, isLoading: false);

      // Returning users with an existing profile sign straight in.
      // New users without an established profile are sent to onboarding to pick their handle.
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
