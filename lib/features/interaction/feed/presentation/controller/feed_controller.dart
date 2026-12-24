import 'package:flutter/widgets.dart';

import 'package:quest/core/models/creator_video.dart';

/// Central controller for the TikTok-style creator feed.
///
/// ── Responsibilities ────────────────────────────────────────────────────────
/// 1. Owns the canonical list of [videos] and the [currentIndex].
/// 2. Manages pagination triggers — distinguishes between:
///      • Silent prefetch (user approaching end at normal speed, no loader)
///      • Urgent fetch   (user within 2 items of end, show loader via [isLoadingMore])
/// 3. Implements "Dwell Debouncing" — only activates a page after one frame.
///
/// ── Performance ─────────────────────────────────────────────────────────────
/// Uses [ValueNotifier] to keep the UI "reactive" without calling setState
/// on the entire feed list widget.
///
/// ── Reverse-Scroll Preservation ─────────────────────────────────────────────
/// Videos are ONLY ever appended — never spliced or removed from the front.
/// PageController(keepPage: true) maintains the scroll position. This means
/// upward scrolling always shows the exact historical order with no corruption.
class FeedController {
  final ValueNotifier<List<CreatorVideo>> videos =
      ValueNotifier<List<CreatorVideo>>([]);
  final ValueNotifier<int> currentIndex = ValueNotifier<int>(0);

  /// Emits the index of the video that has "dwelled" (stayed in view for at
  /// least one rendered frame). This is what truly triggers playback and analytics.
  final ValueNotifier<int> activeIndex = ValueNotifier<int>(0);

  /// True while the very first page of videos is loading so the UI renders a
  /// spinner instead of flashing an empty state.
  final ValueNotifier<bool> isInitialLoading = ValueNotifier<bool>(true);

  /// True when an URGENT fetch (within [_urgentThreshold] of end) is in flight.
  /// The feed screen listens to this to show a bottom pagination spinner.
  final ValueNotifier<bool> isLoadingMore = ValueNotifier<bool>(false);

  bool _disposed = false;

  // Tracks the pending dwell index so rapid swipes only commit the last one.
  int? _pendingDwellIndex;

  bool _isFetchingMore = false;

  /// Called when the user is within [_silentThreshold] items of the end.
  /// The provider fetches silently — no loading indicator is shown.
  final VoidCallback? onSilentPrefetch;

  /// Called when the user is within [_urgentThreshold] items of the end
  /// AND a fetch is still in progress. The screen can choose to show a loader.
  final VoidCallback? onFetchMore;

  /// Number of remaining items that triggers a SILENT background prefetch.
  static const int _silentThreshold = 5;

  /// Number of remaining items that triggers an URGENT fetch with a loader.
  static const int _urgentThreshold = 2;

  FeedController({this.onSilentPrefetch, this.onFetchMore});

  void setVideos(List<CreatorVideo> newVideos) {
    if (_disposed) return;
    videos.value = List.of(newVideos);
    _isFetchingMore = false;
    isLoadingMore.value = false;
    isInitialLoading.value = false;
  }

  void setInitialLoadComplete() {
    if (_disposed) return;
    isInitialLoading.value = false;
  }

  void removeVideo(String videoId) {
    if (_disposed) return;
    videos.value = videos.value.where((v) => v.id != videoId).toList();
  }

  void insertVideoTop(CreatorVideo video) {
    if (_disposed) return;
    videos.value = [video, ...videos.value];
  }

  void appendVideos(List<CreatorVideo> moreVideos) {
    if (_disposed) return;
    videos.value = [...videos.value, ...moreVideos];
    _isFetchingMore = false;
    isLoadingMore.value = false;
  }

  void toggleLike(String videoId) {
    if (_disposed) return;
    final list = List<CreatorVideo>.from(videos.value);
    final idx = list.indexWhere((v) => v.id == videoId);
    if (idx == -1) return;

    final video = list[idx];
    final newLiked = !video.isLiked;
    final newCount = newLiked
        ? video.likeCount + 1
        : (video.likeCount > 0 ? video.likeCount - 1 : 0);

    list[idx] = video.copyWith(
      isLiked: newLiked,
      likeCount: newCount,
    );
    videos.value = list;
  }

  void setLikeState(
    String videoId, {
    required bool isLiked,
    required int likeCount,
  }) {
    if (_disposed) return;
    final list = List<CreatorVideo>.from(videos.value);
    final idx = list.indexWhere((v) => v.id == videoId);
    if (idx == -1) return;
    list[idx] = list[idx].copyWith(isLiked: isLiked, likeCount: likeCount);
    videos.value = list;
  }

  void applyCommentCountDelta(String videoId, int delta) {
    if (_disposed || delta == 0) return;
    final list = List<CreatorVideo>.from(videos.value);
    final idx = list.indexWhere((v) => v.id == videoId);
    if (idx == -1) return;

    final video = list[idx];
    final nextCount = (video.commentCount + delta).clamp(0, 1 << 30);
    list[idx] = video.copyWith(commentCount: nextCount);
    videos.value = list;
  }

  void incrementCommentCount(String videoId) =>
      applyCommentCountDelta(videoId, 1);

  void decrementCommentCount(String videoId) =>
      applyCommentCountDelta(videoId, -1);

  void incrementShareCount(String videoId) {
    if (_disposed) return;
    final list = List<CreatorVideo>.from(videos.value);
    final idx = list.indexWhere((v) => v.id == videoId);
    if (idx == -1) return;

    final video = list[idx];
    list[idx] = video.copyWith(
      shareCount: video.shareCount + 1,
    );
    videos.value = list;
  }

  /// Syncs live counter updates pushed via Supabase Realtime for a loaded video.
  void applyRealtimeCounts(
    String videoId, {
    int? likeCount,
    int? commentCount,
    int? shareCount,
  }) {
    if (_disposed) return;
    final list = List<CreatorVideo>.from(videos.value);
    final idx = list.indexWhere((v) => v.id == videoId);
    if (idx == -1) return;

    final video = list[idx];
    final nextLike = likeCount ?? video.likeCount;
    final nextComment = commentCount ?? video.commentCount;
    final nextShare = shareCount ?? video.shareCount;
    if (nextLike == video.likeCount &&
        nextComment == video.commentCount &&
        nextShare == video.shareCount) {
      return;
    }
    list[idx] = video.copyWith(
      likeCount: nextLike,
      commentCount: nextComment,
      shareCount: nextShare,
    );
    videos.value = list;
  }

  void onPageChanged(int index) {
    if (_disposed) return;
    if (currentIndex.value == index) return;
    currentIndex.value = index;

    final remaining = videos.value.length - 1 - index;

    // ── Urgent fetch (user is at the very end) — show spinner via isLoadingMore ──
    if (remaining <= _urgentThreshold && !_isFetchingMore) {
      _isFetchingMore = true;
      isLoadingMore.value = true;
      onFetchMore?.call();
    }
    // ── Silent prefetch (user approaching end) — no spinner shown ──────────
    else if (remaining <= _silentThreshold && !_isFetchingMore) {
      _isFetchingMore = true;
      // isLoadingMore stays false — silent prefetch has no visible indicator.
      onSilentPrefetch?.call();
    }

    // ── Dwell Debounce ──────────────────────────────────────────────────────
    // Record the pending index and schedule a post-frame callback. If the user
    // scrolls again before the frame renders, _pendingDwellIndex is overwritten
    // and the stale callback becomes a no-op (the index won't match). This
    // eliminates the UAF bug where a Timer fired after ValueNotifier.dispose().
    _pendingDwellIndex = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;
      if (_pendingDwellIndex != index) return; // User already scrolled further
      activeIndex.value = index;
    });
  }

  /// Called by the feed screen after fetchMore/prefetch completes so the gate
  /// is released and further pagination can trigger.
  void onFetchComplete() {
    if (_disposed) return;
    _isFetchingMore = false;
    isLoadingMore.value = false;
  }

  void dispose() {
    _disposed = true;
    videos.dispose();
    currentIndex.dispose();
    activeIndex.dispose();
    isInitialLoading.dispose();
    isLoadingMore.dispose();
  }
}
