import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/services/share/app_share_bridge.dart';

/// Holds the active or auth-deferred inbound share payload.
class InboundShareState {
  /// Payload ready to be routed/presented by the UI.
  final InboundSharePayload? activePayload;

  /// Payload held in memory while a guest or signed-out user signs in.
  final InboundSharePayload? deferredForAuth;

  const InboundShareState({
    this.activePayload,
    this.deferredForAuth,
  });

  InboundShareState copyWith({
    InboundSharePayload? activePayload,
    bool clearActive = false,
    InboundSharePayload? deferredForAuth,
    bool clearDeferred = false,
  }) {
    return InboundShareState(
      activePayload:
          clearActive ? null : (activePayload ?? this.activePayload),
      deferredForAuth:
          clearDeferred ? null : (deferredForAuth ?? this.deferredForAuth),
    );
  }
}

/// Manages cold-start + warm inbound Android shares, guest/auth deferral,
/// and cache cleanup on send, cancel, or logout.
class InboundShareNotifier extends Notifier<InboundShareState> {
  StreamSubscription<InboundSharePayload>? _subscription;
  bool _initialized = false;
  String _lastDirectShareSignature = '';

  @override
  InboundShareState build() {
    ref.onDispose(() {
      _subscription?.cancel();
      _subscription = null;
    });
    return const InboundShareState();
  }

  /// Starts listening for cold-start and warm inbound shares once.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    _subscription = AppShareBridge.inboundStream.listen(
      receivePayload,
      onError: (Object error) {
        debugPrint('[InboundShareNotifier] Stream error: $error');
      },
    );

    final initial = await AppShareBridge.getInitialShare();
    if (initial != null) {
      receivePayload(initial);
    }
  }

  /// Enqueues an incoming share payload for routing.
  void receivePayload(InboundSharePayload payload) {
    state = state.copyWith(activePayload: payload, clearDeferred: true);
  }

  /// Moves the active payload into auth-deferred storage until sign-in finishes.
  void deferForAuth(InboundSharePayload payload) {
    state = state.copyWith(clearActive: true, deferredForAuth: payload);
  }

  /// Promotes any auth-deferred payload back to active once the user is a member.
  void resumeDeferredAfterLogin() {
    final deferred = state.deferredForAuth;
    if (deferred == null) return;
    state = state.copyWith(activePayload: deferred, clearDeferred: true);
  }

  /// Clears the active payload once routed or handed off.
  void markHandled({bool clearCache = false}) {
    state = state.copyWith(clearActive: true);
    if (clearCache) {
      unawaited(AppShareBridge.clearInboundCache());
    }
  }

  /// Cancels any pending or deferred share and purges temporary cached files.
  Future<void> discardAll() async {
    state = const InboundShareState();
    await AppShareBridge.clearInboundCache();
  }

  /// Pushes top recent non-AI chats to Android Direct Share only when changed.
  void syncDirectShareContacts(List<({String id, String name})> recent) {
    final signature = recent.map((t) => '${t.id}:${t.name}').join('|');
    if (signature == _lastDirectShareSignature) return;
    _lastDirectShareSignature = signature;
    for (final contact in recent) {
      unawaited(
        AppShareBridge.pushDirectShareContact(
          chatId: contact.id,
          displayName: contact.name,
        ),
      );
    }
  }

  /// Full cleanup on user logout: drops pending shares, purges cache, and
  /// removes Direct Share contact shortcuts so another account cannot see them.
  Future<void> handleLogout() async {
    _lastDirectShareSignature = '';
    state = const InboundShareState();
    await Future.wait([
      AppShareBridge.clearInboundCache(),
      AppShareBridge.clearDirectShareContacts(),
    ]);
  }
}

final inboundShareProvider =
    NotifierProvider<InboundShareNotifier, InboundShareState>(
  InboundShareNotifier.new,
);
