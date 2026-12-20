import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NetworkInfo {
  final Connectivity _connectivity;

  NetworkInfo(this._connectivity);

  Future<bool> get isConnected async {
    try {
      final results = await _connectivity.checkConnectivity();
      if (results.isEmpty) return true;
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  }

  Stream<bool> get onConnectivityChanged {
    return _connectivity.onConnectivityChanged.map(
      (results) =>
          results.isEmpty || results.any((r) => r != ConnectivityResult.none),
    );
  }
}

final networkInfoProvider = Provider<NetworkInfo>((ref) {
  return NetworkInfo(Connectivity());
});

/// Reactive stream notifier for real-time online/offline status throughout the entire app
final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final net = ref.watch(networkInfoProvider);
  // Yield initial check immediately
  yield await net.isConnected;
  // Yield subsequent changes
  yield* net.onConnectivityChanged;
});
