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
            content: const Text(
              'Please select a community to share with.',
            ),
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
          content: const Text(
            'Please choose at least one destination (Story, Feed, or Guild).',
          ),
          backgroundColor: context.colors.crimson,
        ),
      );
      return;
    }

    final router = GoRouter.of(context);
    HapticFeedback.heavyImpact();
    _updateState(() {
      _isUploading = true;
      _uploadStatus = _isTextMode
          ? 'Publishing text insight…'
          : 'Preparing media…';
      _usedFallback = false;
    });

    void updateStatus(String msg) {
      if (mounted) _updateState(() => _uploadStatus = msg);
      try {
        AppNotificationService().showUploadProgress(msg);
      } catch (_) {}
    }

    try {
      String? mediaUrl;
      String? muxPlaybackId;
      String? muxAssetId;
      final supabase = Supabase.instance.client;

      // Only upload media if not pure text mode
      if (!_isTextMode &&
          _effectiveMediaPath != null &&
          _effectiveMediaPath!.isNotEmpty) {
        if (kIsWeb) {
          Uint8List? bytes;
          try {
            final xFile = XFile(_effectiveMediaPath!);
            bytes = await xFile.readAsBytes();
          } catch (err) {
            debugPrint('Web bytes error: $err');
          }

          if (bytes != null && bytes.isNotEmpty) {
            if (_isCurrentVideo) {
              final result =
                  await MediaServiceGateway.uploadVideoBytes(
                bytes,
                MediaPurpose.feed,
                onStatus: updateStatus,
              );
              if (result != null) {
                _usedFallback = result.usedFallback;
                if (result.usedFallback) {
                  mediaUrl = result.url;
                } else {
                  muxPlaybackId = result.url;
                  muxAssetId = result.assetId;
                }
              } else {
                throw Exception(
                  'Video upload to Mux/Cloudinary failed. Please check network connection.',
                );
              }
            } else {
              updateStatus('Uploading image…');
              final imageBytes =
                  widget.payload?.burnedMediaBytes ?? bytes;
              mediaUrl =
                  await MediaServiceGateway.uploadImageBytes(
                imageBytes,
                MediaPurpose.feed,
              );
              if (mediaUrl == null || !mediaUrl.startsWith('http')) {
                throw Exception(
                  'Image upload to Cloudinary failed. Please check network connection.',
                );
              }
            }
          } else {
            throw Exception('Media file bytes are empty or unreadable.');
          }
        } else {
          if (!_effectiveMediaPath!.startsWith('http')) {
            final file = File(_effectiveMediaPath!);
            if (_isCurrentVideo) {
              final result =
                  await MediaServiceGateway.uploadVideo(
                file,
                MediaPurpose.feed,
                onStatus: updateStatus,
              );
              if (result != null) {
                _usedFallback = result.usedFallback;
                if (result.usedFallback) {
                  mediaUrl = result.url;
                } else {
                  muxPlaybackId = result.url;
                  muxAssetId = result.assetId;
                }
              } else {
                throw Exception(
                  'Video upload to Mux/Cloudinary failed. Please check network connection.',
                );
              }
            } else {
              updateStatus('Uploading image…');
              mediaUrl =
                  await MediaServiceGateway.uploadImage(
                file,
                MediaPurpose.feed,
              );
              if (mediaUrl == null || !mediaUrl.startsWith('http')) {
                throw Exception(
                  'Image upload to Cloudinary failed. Please check network connection.',
                );
              }
            }
          } else {
            mediaUrl = _effectiveMediaPath;
          }
        }

        if (!_isTextMode &&
            (mediaUrl == null || !mediaUrl.startsWith('http')) &&
            (muxPlaybackId == null || muxPlaybackId.isEmpty)) {
          throw Exception('Cannot publish: Media upload failed or invalid remote URL.');
        }
      }

      updateStatus('Publishing experience…');
      List<dynamic> videosJson = [];
      bool publishSucceeded = false;

      final videoOverlaysJson = _isCurrentVideo
          ? _effectivePayload.overlayItems
              .map((e) => e.toJson())
              .toList()
          : const <Map<String, dynamic>>[];

      try {
        final res = await supabase.functions.invoke(
          'publish-experience',
          body: {
            'media_url': mediaUrl,
            'mux_playback_id': muxPlaybackId,
            'mux_asset_id': muxAssetId,
            'caption': _captionController.text.trim(),
            'is_muted': _effectivePayload.isMuted,
            'overlay_items': videoOverlaysJson,
            'destinations': destinations,
            'community_id': _shareToCommunities
                ? _selectedCommunity?.id
                : null,
            'quest_id': _selectedQuest?.id,
          },
        );

        final data = res.data;
        if (res.status < 400 && data != null && data['success'] == true) {
          videosJson = data['videos'] ?? [];
          publishSucceeded = true;
        } else if (data != null && data['error'] != null) {
          debugPrint('[ShareExperience] publish-experience backend error: ${data['error']}');
          publishSucceeded = false;
          if (mounted) {
            updateStatus('Server error — saving locally…');
          }
        }
      } catch (invokeErr) {
        debugPrint('[ShareExperience] publish-experience invocation error: $invokeErr');
        publishSucceeded = false;
        // Surface the error to the user instead of silently falling back
        if (mounted) {
          updateStatus('Network error — saving locally…');
        }
      }

      // If edge function returned persisted videos, map them; otherwise use local optimistic fallback
      if (publishSucceeded && videosJson.isNotEmpty) {
        if (_shareToFeed) {
          final feedVideoJson = videosJson.firstWhere(
            (v) => v['video_type'] == 'feed',
            orElse: () => null,
          );
          if (feedVideoJson != null) {
            try {
              final newFeedVideo = CreatorVideo.fromJson(
                feedVideoJson,
              );
              ref
                  .read(feedControllerProvider)
                  .insertVideoTop(newFeedVideo);
              ref
                  .read(creatorVideosProvider.notifier)
                  .addVideoLocally(newFeedVideo);
            } catch (_) {}
          }
        }

        if (_shareToStory) {
          final storyJson = videosJson.firstWhere(
            (v) => v['video_type'] == 'story',
            orElse: () => null,
          );
          if (storyJson != null) {
            try {
              final userProfile = ref.read(userProvider).value;
              final enrichedJson = Map<String, dynamic>.from(
                storyJson as Map,
              );
              enrichedJson['authorName'] ??=
                  userProfile?.username ?? userProfile?.name ?? 'Explorer';
              enrichedJson['authorAvatar'] ??= userProfile?.avatarUrl;
              enrichedJson['isMe'] = true;
              final newStory = StoryItem.fromJson(
                enrichedJson,
              );
              if (_effectiveMediaPath != null &&
                  _effectiveMediaPath!.isNotEmpty &&
                  !_effectiveMediaPath!.startsWith('http')) {
                await ref
                    .read(storiesProvider.notifier)
                    .cacheSenderStoryLocally(
                      newStory,
                      _effectiveMediaPath!,
                    );
              } else {
                ref
                    .read(storiesProvider.notifier)
                    .addStoryLocally(newStory);
              }
            } catch (_) {}
          }
        }
      } else {
        // Offline / Guest / Local Fallback: Optimistically insert locally so content is never lost
        final userProfile = ref.read(userProvider).value;
        final currentUserId = supabase.auth.currentUser?.id ?? 'guest';
        final currentUsername = userProfile?.username ?? userProfile?.name ?? 'Explorer';
        final currentAvatar = userProfile?.avatarUrl;
        final postTitle = _captionController.text.trim().isNotEmpty
            ? _captionController.text.trim().split('\n').first
            : 'New Experience';
        final postDesc = _captionController.text.trim();
        final finalMedia = mediaUrl ??
            (muxPlaybackId != null
                ? 'https://stream.mux.com/$muxPlaybackId.m3u8'
                : (_effectiveMediaPath ?? ''));

        if (_shareToFeed) {
          try {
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
              durationSeconds: 15,
              muxPlaybackId: muxPlaybackId,
              visibility: 'public',
              overlayItems: _isCurrentVideo
                  ? _effectivePayload.overlayItems
                  : const [],
            );
            ref
                .read(feedControllerProvider)
                .insertVideoTop(localFeedVideo);
            ref
                .read(creatorVideosProvider.notifier)
                .addVideoLocally(localFeedVideo);
          } catch (err) {
            debugPrint('[ShareExperience] Local feed insert note: $err');
          }
        }

        if (_shareToStory) {
          try {
            final localStory = StoryItem(
              id: 'story_${DateTime.now().millisecondsSinceEpoch}',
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
            ref
                .read(storiesProvider.notifier)
                .addStory(localStory);
          } catch (err) {
            debugPrint('[ShareExperience] Local story insert note: $err');
          }
        }
      }

      // Award Quest XP if linked
      if (_selectedQuest != null) {
        try {
          await ref
              .read(userProvider.notifier)
              .addXp(_selectedQuest!.xp);
        } catch (_) {}
      }

      try {
        await AppNotificationService().showUploadComplete(
          usedFallback: _usedFallback,
        );
      } catch (_) {}

      if (!mounted) return;
      HapticFeedback.lightImpact();

      final String snackMessage;
      final Color snackColor;
      if (publishSucceeded) {
        snackMessage = _selectedQuest != null
            ? '🎉 Published & +${_selectedQuest!.xp} XP Awarded!'
            : _usedFallback
            ? '🎉 Shared via backup storage!'
            : '🎉 Experience Shared Successfully!';
        snackColor = this.context.colors.emerald;
      } else {
        snackMessage = '💾 Saved locally — syncing in background.';
        snackColor = this.context.colors.questBlue;
      }

      // 1. Dispatch persistent floating snackbar on root messenger key
      rootScaffoldMessengerKey.currentState?.removeCurrentSnackBar();
      rootScaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(LucideIcons.circleCheck, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  snackMessage,
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
                ),
              ),
            ],
          ),
          backgroundColor: snackColor,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

      // 2. Unwind navigation stack so the screen NEVER gets stuck
      _updateState(() {
        _isUploading = false;
      });

      // Invalidate community posts if shared to a community
      if (_shareToCommunities && _selectedCommunity != null) {
        ref.invalidate(communityPostsProvider(_selectedCommunity!.id));
      }

      if (_shareToFeed) {
        router.go('/feed');
      } else if (_shareToStory) {
        router.go('/home');
      } else if (_shareToCommunities && _selectedCommunity != null) {
        router.go('/communities/${_selectedCommunity!.id}');
      } else {
        router.go('/feed');
      }
    } catch (e) {
      try {
        await AppNotificationService().showUploadFailed();
      } catch (_) {}
      rootScaffoldMessengerKey.currentState?.removeCurrentSnackBar();
      rootScaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text('Error sharing experience: $e'),
          backgroundColor: AppColors.crimson,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        _updateState(() {
          _isUploading = false;
        });
      }
    }
  }
}
