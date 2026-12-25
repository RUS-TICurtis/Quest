import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/video/mux_stream_url_optimizer.dart';
import 'package:video_player/video_player.dart';

class PoolEntry {
  final VideoPlayerController controller;
  bool isInitialized = false;
  bool isError = false;

  PoolEntry(this.controller);
}

/// Hardware-safe 3-decoder video controller pool (`N-1, N, N+1`) with
/// network-aware Mux HLS resolution capping (`720p` cellular / `1080p` Wi-Fi),
/// persistent mute state, and playback speed controls.
class FeedVideoPool extends Notifier<int> {
  final Map<int, PoolEntry> _entries = {};
  List<String> _urls = [];
  int _currentIndex = 0;
  bool _isGloballyPaused = false;
  bool _isMuted = false;
  double _playbackSpeed = 1.0;
  int _generation = 0;
  bool _disposed = false;

  bool get isMuted => _isMuted;
  double get playbackSpeed => _playbackSpeed;

  @override
  int build() {
    _disposed = false;
    try {
      _isMuted = ref.read(localStorageServiceProvider).feedMuted;
    } catch (_) {}
    ref.onDispose(_disposeAll);
    return 0;
  }

  void _disposeAll() {
    _disposed = true;
    _generation++;
    for (final entry in _entries.values) {
      entry.controller.dispose();
    }
    _entries.clear();
  }

  /// Disposes all controllers and resets the pool (e.g. when clearing media cache).
  void clearAll() {
    _generation++;
    for (final entry in _entries.values) {
      entry.controller.dispose();
    }
    _entries.clear();
    _urls = [];
    _currentIndex = 0;
    if (!_disposed) state++;
  }

  void setVideos(List<String> urls) {
    final bool isReset = _urls.isNotEmpty &&
        (urls.length < _urls.length ||
            (urls.isNotEmpty && _urls.first != urls.first));
    if (isReset) {
      _generation++;
      for (final entry in _entries.values) {
        entry.controller.dispose();
      }
      _entries.clear();
      _currentIndex = 0;
    }
    _urls = urls;
    if (_urls.isNotEmpty) {
      _activateWindow(_currentIndex);
    }
  }

  void onPageChanged(int index) {
    if (index == _currentIndex) return;

    final prev = _entries[_currentIndex]?.controller;
    prev?.pause();
    if (_playbackSpeed != 1.0) {
      _playbackSpeed = 1.0;
      prev?.setPlaybackSpeed(1.0);
    }

    _currentIndex = index;

    final current = _entries[_currentIndex]?.controller;
    if (current != null) {
      current.setVolume(_isMuted ? 0.0 : 1.0);
      if (!_isGloballyPaused) {
        current.play();
      }
    }

    _activateWindow(_currentIndex);
    _disposeOutsideWindow(_currentIndex);
  }

  void setGlobalPause(bool paused) {
    _isGloballyPaused = paused;
    if (paused) {
      _entries[_currentIndex]?.controller.pause();
    } else {
      _entries[_currentIndex]?.controller.play();
    }
  }

  Future<void> toggleMute() async {
    _isMuted = !_isMuted;
    final volume = _isMuted ? 0.0 : 1.0;
    for (final entry in _entries.values) {
      if (entry.isInitialized) {
        await entry.controller.setVolume(volume);
      }
    }
    try {
      await ref.read(localStorageServiceProvider).setFeedMuted(_isMuted);
    } catch (_) {}
    if (!_disposed) state++;
  }

  Future<void> setPlaybackSpeed(double speed) async {
    _playbackSpeed = speed;
    final current = _entries[_currentIndex];
    if (current != null && current.isInitialized) {
      await current.controller.setPlaybackSpeed(speed);
    }
    if (!_disposed) state++;
  }

  Future<void> _activateWindow(int centerIndex) async {
    bool wifiOnly = false;
    try {
      wifiOnly = ref.read(localStorageServiceProvider).wifiOnly;
    } catch (_) {}

    final bool isDesktop = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.linux);

    bool isWifiOrEthernet = true;
    try {
      final results = await Connectivity().checkConnectivity();
      isWifiOrEthernet = results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet) ||
          (isDesktop &&
              !results.contains(ConnectivityResult.mobile) &&
              !results.contains(ConnectivityResult.none));
    } catch (_) {}

    final bool isCellular = !isWifiOrEthernet;
    final bool allowPreload = !wifiOnly || isWifiOrEthernet;

    if (_disposed) return;

    // Hardware-safe 3-decoder window (N-1, N, N+1) on Wi-Fi; N..N+1 on cellular;
    // N only when Wi-Fi-only is enabled on cellular.
    final int start = allowPreload && !isCellular ? centerIndex - 1 : centerIndex;
    final int end = allowPreload ? centerIndex + 1 : centerIndex;

    for (int i = start; i <= end; i++) {
      if (i >= 0 && i < _urls.length) {
        if (!_entries.containsKey(i)) {
          _initializeEntry(
            i,
            autoPlay: i == _currentIndex && !_isGloballyPaused,
            isCellular: isCellular,
          );
        }
      }
    }
  }

  Future<void> _initializeEntry(
    int index, {
    required bool autoPlay,
    required bool isCellular,
  }) async {
    final String rawUrl = _urls[index];
    if (rawUrl.isEmpty || _disposed) return;

    final String optimizedUrl = MuxStreamUrlOptimizer.optimizeStreamUrl(
      rawUrl,
      isCellular: isCellular,
    );

    final int entryGeneration = _generation;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(optimizedUrl),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    final entry = PoolEntry(controller);
    _entries[index] = entry;

    try {
      await controller.initialize();
      if (_disposed ||
          entryGeneration != _generation ||
          _entries[index] != entry) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      entry.isInitialized = true;

      if (index == _currentIndex && !_isGloballyPaused) {
        await controller.setPlaybackSpeed(_playbackSpeed);
        await controller.play();
      }
      state++;
    } catch (e) {
      debugPrint('[FeedVideoPool] Init error at $index: $e');
      if (_disposed || entryGeneration != _generation) {
        await controller.dispose();
        return;
      }
      entry.isError = true;
      state++;
    }
  }

  void _disposeOutsideWindow(int centerIndex) {
    final keysToRemove = <int>[];
    for (final key in _entries.keys) {
      if (key < centerIndex - 1 || key > centerIndex + 1) {
        keysToRemove.add(key);
      }
    }

    for (final key in keysToRemove) {
      final entry = _entries.remove(key);
      entry?.controller.dispose();
    }
  }

  /// Disposes all preloaded controllers except [_currentIndex] to reclaim memory.
  void trimToCurrent() {
    final keysToRemove = _entries.keys
        .where((k) => k != _currentIndex)
        .toList();
    for (final key in keysToRemove) {
      final entry = _entries.remove(key);
      entry?.controller.dispose();
    }
  }

  VideoPlayerController? getController(int index) {
    return _entries[index]?.controller;
  }

  bool isInitialized(int index) {
    return _entries[index]?.isInitialized ?? false;
  }

  bool isError(int index) {
    return _entries[index]?.isError ?? false;
  }
}

final feedVideoPoolProvider = NotifierProvider<FeedVideoPool, int>(() {
  return FeedVideoPool();
});

final eventsVideoPoolProvider =
    NotifierProvider.autoDispose<FeedVideoPool, int>(() {
  return FeedVideoPool();
});

final storiesVideoPoolProvider =
    NotifierProvider.autoDispose<FeedVideoPool, int>(() {
  return FeedVideoPool();
});
