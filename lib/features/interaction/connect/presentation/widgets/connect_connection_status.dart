import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Telegram-style real-time network & delta-sync status for Connect's AppBar.
enum ConnectSyncStatus {
  connected,
  waitingForNetwork,
  connecting,
  updating,
}

/// Emits live connectivity state (`true` = online, `false` = offline).
final _connectivityOnlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  bool hasNetwork(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  try {
    final initial = await connectivity.checkConnectivity();
    yield hasNetwork(initial);
  } catch (_) {
    yield true;
  }

  await for (final results in connectivity.onConnectivityChanged) {
    yield hasNetwork(results);
  }
});

/// Combines device connectivity and [chatProvider] loading/sync state into
/// [ConnectSyncStatus] for [ConnectAppBarTitle].
final connectSyncStatusProvider = Provider<ConnectSyncStatus>((ref) {
  final onlineAsync = ref.watch(_connectivityOnlineProvider);
  final isOnline = onlineAsync.value ?? true;
  if (!isOnline) {
    return ConnectSyncStatus.waitingForNetwork;
  }

  final chatAsync = ref.watch(chatProvider);
  if (chatAsync.isLoading && !chatAsync.hasValue) {
    return ConnectSyncStatus.connecting;
  }
  if (chatAsync.isRefreshing) {
    return ConnectSyncStatus.updating;
  }
  return ConnectSyncStatus.connected;
});

/// Adaptive AppBar title morphing smoothly (`AnimatedSwitcher`, 200ms) between
/// [idleTitle] and live network/sync states with a 14dp spinner.
class ConnectAppBarTitle extends StatelessWidget {
  final String idleTitle;
  final ConnectSyncStatus status;

  const ConnectAppBarTitle({
    super.key,
    required this.idleTitle,
    required this.status,
  });

  String get _label {
    switch (status) {
      case ConnectSyncStatus.connected:
        return idleTitle;
      case ConnectSyncStatus.waitingForNetwork:
        return 'Waiting for network…';
      case ConnectSyncStatus.connecting:
        return 'Connecting…';
      case ConnectSyncStatus.updating:
        return 'Updating…';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final showSpinner = status != ConnectSyncStatus.connected;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.15),
            end: Offset.zero,
          ).animate(anim),
          child: child,
        ),
      ),
      child: Row(
        key: ValueKey('${status.name}_$idleTitle'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSpinner) ...[
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.questBlue,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              _label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: showSpinner ? 15.5 : 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
