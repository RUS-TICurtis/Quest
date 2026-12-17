import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/env/env.dart';
import 'package:quest/features/identity/auth/data/desktop_oauth_server_stub.dart'
    if (dart.library.io) 'package:quest/features/identity/auth/data/desktop_oauth_server.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AuthRepository {
  Stream<User?> get authStateChanges;
  User? get currentUser;
  Future<void> signOut();
  Future<User?> signInWithEmail(String email, String password);
  Future<AuthResponse> signUpWithEmail(
    String email,
    String password,
    String name,
  );
  Future<AuthResponse?> signInWithGoogleNative();
  Future<AuthResponse> signInAnonymously();

  /// Whether a Quest profile exists for [userId] with onboarding finished.
  Future<bool> hasCompletedProfile(String userId);
}

class SupabaseAuthRepository implements AuthRepository {
  final SupabaseClient _client;

  SupabaseAuthRepository(this._client);

  @override
  Stream<User?> get authStateChanges {
    return _client.auth.onAuthStateChange.map((data) => data.session?.user);
  }

  @override
  User? get currentUser => _client.auth.currentSession?.user;

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        // Clear the cached Google account so the chooser is shown next time.
        await GoogleSignIn().signOut();
      } catch (_) {
        // Not signed in with Google on this device — nothing to clear.
      }
    }
  }

  @override
  Future<bool> hasCompletedProfile(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select('onboarding_completed, username, archetypes, level')
          .eq('id', userId)
          .maybeSingle();
      if (row == null) return false;
      final isDone = row['onboarding_completed'] == true;
      final hasUsername =
          (row['username'] as String?)?.trim().isNotEmpty == true;
      final rawArchetypes = row['archetypes'];
      final hasArchetypes = rawArchetypes is List && rawArchetypes.isNotEmpty;
      final hasLevel = ((row['level'] as num?)?.toInt() ?? 1) > 1;
      return isDone || hasUsername || hasArchetypes || hasLevel;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<User?> signInWithEmail(String email, String password) async {
    final response = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    return response.user;
  }

  @override
  Future<AuthResponse> signUpWithEmail(
    String email,
    String password,
    String name,
  ) async {
    // Intentionally omit `username` so new email accounts are routed through
    // `/onboarding` to choose their own verified handle, play style & archetypes.
    final response = await _client.auth.signUp(
      email: email,
      password: password,
      data: {'name': name, 'full_name': name, 'display_name': name},
    );
    return response;
  }

  @override
  Future<AuthResponse?> signInWithGoogleNative() async {
    if (kIsWeb) {
      await _client.auth.signInWithOAuth(OAuthProvider.google);
      return null;
    }

    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return signInWithGoogleDesktopOAuth(_client);
    }

    final webClientId = Env.googleWebClientId;
    final iosClientId = Env.googleIosClientId;

    if (webClientId == null || webClientId.trim().isEmpty) {
      throw const AuthException(
        'Google Web Client ID is not configured. Please set GOOGLE_WEB_CLIENT_ID in your .env file.',
      );
    }

    final GoogleSignIn googleSignIn = GoogleSignIn(
      clientId: iosClientId,
      serverClientId: webClientId,
      scopes: ['email', 'profile', 'openid'],
    );

    GoogleSignInAccount? googleUser;
    try {
      googleUser = await googleSignIn.signIn();
    } on PlatformException catch (e) {
      final errString = e.toString();
      if (errString.contains('10') || errString.contains('DEVELOPER_ERROR')) {
        throw const AuthException(
          'Google Sign-In configuration error (Developer Error 10):\n'
          'The SHA-1 fingerprint is not registered in Google Cloud Console under an Android OAuth Client ID for package "com.quest.quest".',
        );
      }
      throw AuthException(
        'Google Sign-In failed: ${e.message ?? e.toString()}',
      );
    }

    if (googleUser == null) {
      // User dismissed or cancelled the modal
      return null;
    }

    final googleAuth = await googleUser.authentication;
    final idToken = googleAuth.idToken;
    final accessToken = googleAuth.accessToken;

    if (idToken == null) {
      throw const AuthException(
        'No Google ID token was returned by the sign-in modal.',
      );
    }

    final response = await _client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: accessToken,
    );

    return response;
  }

  @override
  Future<AuthResponse> signInAnonymously() async {
    return await _client.auth.signInAnonymously();
  }
}
