import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

const _preferredOAuthPorts = [43821, 43822, 43823, 43824, 43825];

Future<HttpServer> _bindLoopbackOAuthServer() async {
  for (final port in _preferredOAuthPorts) {
    try {
      return await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    } on SocketException {
      continue;
    }
  }
  return HttpServer.bind(InternetAddress.loopbackIPv4, 0);
}

/// Runs a temporary loopback HTTP callback server on desktop (Windows/macOS/Linux)
/// so Supabase PKCE Google OAuth redirects back into the app instead of failing
/// without a registered custom OS URL scheme.
Future<AuthResponse?> signInWithGoogleDesktopOAuth(SupabaseClient client) async {
  final server = await _bindLoopbackOAuthServer();
  final redirectUri = 'http://127.0.0.1:${server.port}/auth/callback';

  try {
    final launched = await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: redirectUri,
      authScreenLaunchMode: LaunchMode.externalApplication,
      queryParams: const {'prompt': 'select_account'},
    );
    if (!launched) {
      throw const AuthException('Could not open browser for Google sign-in.');
    }

    final completer = Completer<Uri>();
    late final StreamSubscription<HttpRequest> sub;
    sub = server.listen((HttpRequest request) async {
      if (request.uri.path == '/favicon.ico') {
        request.response
          ..statusCode = HttpStatus.notFound
          ..close();
        return;
      }

      final errorDesc = request.uri.queryParameters['error_description'] ??
          request.uri.queryParameters['error'];
      final escapedError = errorDesc != null
          ? const HtmlEscape().convert(errorDesc)
          : null;

      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.html
        ..write(
          escapedError != null
              ? '<html><body style="font-family:sans-serif;background:#0f172a;color:#f8fafc;display:flex;align-items:center;justify-content:center;height:100vh;"><div><h2>Sign-in failed</h2><p>$escapedError</p></div></body></html>'
              : '<html><body style="font-family:sans-serif;background:#0f172a;color:#f8fafc;display:flex;align-items:center;justify-content:center;height:100vh;"><div><h2>You\'re signed in to Quest!</h2><p>You can close this browser tab and return to the app.</p></div></body></html>',
        );
      await request.response.close();

      if (!completer.isCompleted) {
        completer.complete(
          Uri.parse('http://127.0.0.1:${server.port}${request.uri}'),
        );
      }
      await sub.cancel();
    });

    final callbackUri = await completer.future.timeout(
      const Duration(minutes: 2),
      onTimeout: () {
        sub.cancel();
        throw const AuthException('Google sign-in timed out. Please try again.');
      },
    );

    final error = callbackUri.queryParameters['error_description'] ??
        callbackUri.queryParameters['error'];
    if (error != null && error.isNotEmpty) {
      throw AuthException(error);
    }

    final sessionRes = await client.auth.getSessionFromUrl(callbackUri);
    return AuthResponse(
      session: sessionRes.session,
      user: sessionRes.session.user,
    );
  } finally {
    await server.close(force: true);
  }
}
