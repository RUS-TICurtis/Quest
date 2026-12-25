part of '../story_viewer_modal_v2.dart';

extension _StoryViewerItemsPart on _StoryViewerModalV2State {
  List<sv.StoryItem> _buildStoryItemsForGroup(
    _UserStoryGroup group,
    int groupIdx,
  ) {
    final controller = _storyControllers[groupIdx];
    return group.stories.map((s) {
      final hasLocalCopy = s.localMediaPath != null &&
          s.localMediaPath!.isNotEmpty &&
          File(s.localMediaPath!).existsSync();
      final rawMedia = hasLocalCopy
          ? s.localMediaPath!
          : (s.videoUrl ?? s.content ?? '');
      final hasPlaybackId =
          s.muxPlaybackId != null && s.muxPlaybackId!.isNotEmpty;
      final isLocal = rawMedia.isNotEmpty &&
          (!rawMedia.startsWith('http://') && !rawMedia.startsWith('https://'));

      switch (s.mediaType) {
        case sp.StoryMediaType.video:
        case sp.StoryMediaType.audio:
          if (isLocal) {
            return sv.StoryItem(
              _StoryLocalVideoPlayer(
                key: ValueKey(s.id),
                filePath: rawMedia,
                controller: controller,
              ),
              duration: s.resolvedDuration,
            );
          }

          final url = hasPlaybackId
              ? 'https://stream.mux.com/${s.muxPlaybackId!}.m3u8'
              : rawMedia;
          final thumbnailUrl = MuxStreamUrlOptimizer.deriveThumbnailUrl(
            muxPlaybackId: s.muxPlaybackId,
            videoUrl: s.videoUrl ?? s.content,
          );

          return sv.StoryItem(
            StoryStreamVideoPlayer(
              key: ValueKey(s.id),
              streamUrl: url,
              thumbnailUrl: thumbnailUrl,
              controller: controller,
            ),
            duration: s.resolvedDuration,
          );

        case sp.StoryMediaType.image:
          if (isLocal) {
            return sv.StoryItem.localImage(
              key: ValueKey(s.id),
              filePath: rawMedia,
              controller: controller,
              duration: s.resolvedDuration,
            );
          }
          return sv.StoryItem.pageImage(
            key: ValueKey(s.id),
            url: rawMedia,
            controller: controller,
            duration: s.resolvedDuration,
          );

        case sp.StoryMediaType.text:
          return sv.StoryItem.text(
            key: ValueKey(s.id),
            title: s.caption.isNotEmpty ? s.caption : 'No content',
            backgroundColor: (s.gradient != null && s.gradient!.isNotEmpty)
                ? s.gradient!.first
                : s.ringColor,
            duration: s.resolvedDuration,
          );
      }
    }).toList();
  }
}
