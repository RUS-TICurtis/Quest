part of '../share_experience_screen.dart';

extension _ShareExperiencePublishPart on _ShareExperienceScreenState {
  Future<void> _publishExperience(BuildContext context) async {
    final destinations = <String>[];
    if (_shareToFeed) destinations.add('feed');
    if (_shareToStory) destinations.add('story');
    if (_shareToCommunities) {
      if (_selectedCommunity != null) {
        destinations.add('community');
      } else {
        HapticFeedback.heavyImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Select a group to share with.'),
            backgroundColor: context.colors.crimson,
          ),
        );
        _showCommunityPicker();
        return;
      }
    }

    if (destinations.isEmpty) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Choose at least one destination.'),
          backgroundColor: context.colors.crimson,
        ),
      );
      return;
    }

    HapticFeedback.heavyImpact();
    _updateState(() {
      _isUploading = true;
      _uploadStatus = _isTextMode ? 'Publishing…' : 'Uploading media…';
    });

    final emeraldColor = context.colors.emerald;
    final router = GoRouter.of(context);

    final supabase = Supabase.instance.client;
    final userProfile = ref.read(userProvider).value;
    final currentUserId = supabase.auth.currentUser?.id ?? 'guest';
    final currentUsername =
        userProfile?.username ?? userProfile?.name ?? 'Explorer';
    final currentAvatar = userProfile?.avatarUrl;
    final postDesc = _captionController.text.trim();
    final postTitle =
        postDesc.isNotEmpty ? postDesc.split('\n').first : 'New Experience';

    String? finalMedia;
    String? finalMuxPlaybackId;

    try {
      if (!_isTextMode &&
          _effectiveMediaPath != null &&
          _effectiveMediaPath!.isNotEmpty) {
        if (_effectiveMediaPath!.startsWith('http')) {
          finalMedia = _effectiveMediaPath;
        } else {
          final file = File(_effectiveMediaPath!);
          if (_isCurrentVideo) {
            final result = await MediaServiceGateway.uploadVideo(
              file,
              MediaPurpose.feed,
            );
            if (result != null) {
              if (result.usedFallback) {
                finalMedia = result.url;
              } else {
                finalMuxPlaybackId = result.url;
              }
            } else {
              await _handleOfflineFallback(
                currentUserId: currentUserId,
                currentUsername: currentUsername,
                currentAvatar: currentAvatar,
                postTitle: postTitle,
                postDesc: postDesc,
                mediaUrl: _effectiveMediaPath,
                muxPlaybackId: null,
              );
              return;
            }
          } else {
            final mediaUrl = await MediaServiceGateway.uploadImage(
              file,
              MediaPurpose.feed,
            );
            if (mediaUrl != null && mediaUrl.startsWith('http')) {
              finalMedia = mediaUrl;
            } else {
              await _handleOfflineFallback(
                currentUserId: currentUserId,
                currentUsername: currentUsername,
                currentAvatar: currentAvatar,
                postTitle: postTitle,
                postDesc: postDesc,
                mediaUrl: _effectiveMediaPath,
                muxPlaybackId: null,
              );
              return;
            }
          }
        }
      }

      if (mounted) {
        _updateState(() => _uploadStatus = 'Publishing…');
      }

      final videoOverlaysJson = _isCurrentVideo
          ? _effectivePayload.overlayItems.map((e) => e.toJson()).toList()
          : const <Map<String, dynamic>>[];

      final res = await supabase.functions.invoke(
        'publish-experience',
        body: {
          'media_url': finalMedia,
          'mux_playback_id': finalMuxPlaybackId,
          'mux_asset_id': null,
          'caption': postDesc.isNotEmpty ? postDesc : postTitle,
          'is_muted': _effectivePayload.isMuted,
          'overlay_items': videoOverlaysJson,
          'trim_start_ms': _effectivePayload.trimStartMs,
          'trim_end_ms': _effectivePayload.trimEndMs,
          'destinations': destinations,
          'community_id': _shareToCommunities ? _selectedCommunity?.id : null,
          'quest_id': _selectedQuest?.id,
          'tagged_users': _taggedUsers,
        },
      );

      final data = res.data;
      final isSuccess =
          res.status < 400 && data is Map && data['success'] == true;

      if (isSuccess) {
        if (!mounted) return;
        HapticFeedback.lightImpact();
        final snackMessage = _selectedQuest != null
            ? 'Published & +${_selectedQuest!.xp} XP awarded!'
            : 'Experience shared!';
        _showResultSnackBar(snackMessage, emeraldColor);
        _updateState(() => _isUploading = false);
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted) router.pop();
      } else {
        await _handleOfflineFallback(
          currentUserId: currentUserId,
          currentUsername: currentUsername,
          currentAvatar: currentAvatar,
          postTitle: postTitle,
          postDesc: postDesc,
          mediaUrl: finalMedia ?? _effectiveMediaPath,
          muxPlaybackId: finalMuxPlaybackId,
        );
      }
    } catch (e) {
      debugPrint('[ShareExperience] Publish error: $e');
      await _handleOfflineFallback(
        currentUserId: currentUserId,
        currentUsername: currentUsername,
        currentAvatar: currentAvatar,
        postTitle: postTitle,
        postDesc: postDesc,
        mediaUrl: finalMedia ?? _effectiveMediaPath,
        muxPlaybackId: finalMuxPlaybackId,
      );
    }
  }

  Future<void> _handleOfflineFallback({
    required String currentUserId,
    required String currentUsername,
    required String? currentAvatar,
    required String postTitle,
    required String postDesc,
    required String? mediaUrl,
    required String? muxPlaybackId,
  }) async {
    await _saveDraftLocally(
      currentUserId,
      currentUsername,
      currentAvatar,
      postTitle,
      postDesc,
      mediaUrl,
      muxPlaybackId,
    );
    if (!mounted) return;
    _updateState(() => _isUploading = false);
    _showResultSnackBar(
      'Saved locally. Will sync when back online.',
      context.colors.questBlue,
    );
    context.pop();
  }

  void _showResultSnackBar(String message, Color backgroundColor) {
    rootScaffoldMessengerKey.currentState?.removeCurrentSnackBar();
    rootScaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(LucideIcons.circleCheck, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _saveDraftLocally(
    String currentUserId,
    String currentUsername,
    String? currentAvatar,
    String postTitle,
    String postDesc,
    String? mediaUrl,
    String? muxPlaybackId,
  ) async {
    final finalMedia = mediaUrl ?? '';

    // Persist offline fallback into Drafts / Pending Uploads so it survives restarts
    // and can be retried, edited, or deleted from Profile -> Uploads.
    final persistedDestinations = <String>[
      if (_shareToFeed) 'feed',
      if (_shareToStory) 'story',
      if (_shareToCommunities && _selectedCommunity != null) 'community',
    ];
    try {
      await ref.read(draftUploadsProvider.notifier).saveDraft(
            DraftUploadItem(
              id: 'draft_${DateTime.now().millisecondsSinceEpoch}',
              title: postTitle,
              description: postDesc,
              mediaType: _effectivePayload.mediaType,
              mediaPath: _effectivePayload.mediaPath,
              burnedMediaPath: _effectivePayload.burnedMediaPath,
              destinations: persistedDestinations.isNotEmpty
                  ? persistedDestinations
                  : const ['feed'],
              communityId:
                  _shareToCommunities ? _selectedCommunity?.id : null,
              questId: _selectedQuest?.id,
              taggedUsers: List<String>.from(_taggedUsers),
              isMuted: _effectivePayload.isMuted,
              isHd: _effectivePayload.isHd,
              trimStartMs: _effectivePayload.trimStartMs,
              trimEndMs: _effectivePayload.trimEndMs,
              compressedSizeBytes: _effectivePayload.compressedSizeBytes,
              createdAt: DateTime.now(),
              status: DraftUploadStatus.pending,
              errorMessage: 'Waiting for connection. Tap to retry.',
            ),
          );
    } catch (err) {
      debugPrint('[ShareExperience] Draft persist note: $err');
    }

    if (_shareToFeed) {
      try {
        final durationSecs =
            _effectivePayload.trimmedDuration?.inSeconds ?? 15;
        final localFeedVideo = CreatorVideo(
          id: 'feed_${DateTime.now().millisecondsSinceEpoch}',
          creatorId: currentUserId,
          creatorUsername: currentUsername,
          creatorAvatarUrl: currentAvatar,
          videoUrl: finalMedia,
          thumbnailUrl: muxPlaybackId != null
              ? 'https://image.mux.com/$muxPlaybackId/thumbnail.jpg'
              : finalMedia,
          title: postTitle,
          description: postDesc,
          viewCount: 1,
          likeCount: 0,
          commentCount: 0,
          shareCount: 0,
          createdAt: DateTime.now(),
          engagementScore: 1.0,
          durationSeconds: durationSecs,
          muxPlaybackId: muxPlaybackId,
          visibility: 'public',
          overlayItems: _isCurrentVideo
              ? _effectivePayload.overlayItems
              : const [],
        );
        ref.read(feedControllerProvider).insertVideoTop(localFeedVideo);
        ref
            .read(creatorVideosProvider.notifier)
            .addVideoLocally(localFeedVideo);
      } catch (err) {
        debugPrint('[ShareExperience] Local feed draft insert note: $err');
      }
    }

    if (_shareToStory) {
      try {
        final localStory = StoryItem(
          id: 'story_${DateTime.now().millisecondsSinceEpoch}',
          authorId: currentUserId,
          authorName: currentUsername,
          authorAvatar: currentAvatar,
          caption: postDesc,
          videoUrl: finalMedia,
          muxPlaybackId: muxPlaybackId,
          createdAt: DateTime.now(),
          isMe: true,
          overlayItems: _isCurrentVideo
              ? _effectivePayload.overlayItems
              : const [],
        );
        ref.read(storiesProvider.notifier).addStory(localStory);
      } catch (err) {
        debugPrint('[ShareExperience] Local story draft insert note: $err');
      }
    }

    if (_selectedQuest != null) {
      try {
        await ref.read(userProvider.notifier).addXp(_selectedQuest!.xp);
      } catch (_) {}
    }
  }
}
