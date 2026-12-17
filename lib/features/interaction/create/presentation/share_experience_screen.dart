import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/media/media_service_gateway.dart';
import 'package:quest/core/media/media_purpose.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/features/interaction/feed/data/feed_provider.dart';
import 'package:quest/features/society/communities/data/communities_provider.dart';
import 'package:quest/features/society/communities/data/community_posts_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/identity/profile/data/creator_videos_provider.dart';
import 'package:quest/features/interaction/create/presentation/widgets/sheets/community_picker_sheet.dart';
import 'package:quest/features/interaction/create/presentation/widgets/share/publish_destinations_selector.dart';
import 'package:quest/features/interaction/create/presentation/widgets/sheets/quest_picker_sheet.dart';
import 'package:quest/features/interaction/create/presentation/widgets/share/share_media_thumbnail_card.dart';
import 'package:quest/features/interaction/create/presentation/widgets/sheets/tag_people_picker_sheet.dart';
import 'package:quest/app.dart';

class ShareExperienceScreen extends ConsumerStatefulWidget {
  final CreateSubmissionPayload? payload;
  final String? mediaPath;

  const ShareExperienceScreen({
    super.key,
    this.payload,
    this.mediaPath,
  });

  @override
  ConsumerState<ShareExperienceScreen> createState() =>
      _ShareExperienceScreenState();
}

class _ShareExperienceScreenState extends ConsumerState<ShareExperienceScreen> {
  // Destinations
  bool _shareToStory = true;
  bool _shareToFeed = true;
  bool _shareToCommunities = false;
  Community? _selectedCommunity;

  // Quest Linking
  QuestItem? _selectedQuest;

  final List<String> _taggedUsers = [];
  bool _isUploading = false;
  String _uploadStatus = 'Preparing…';
  bool _usedFallback = false;
  final TextEditingController _captionController = TextEditingController();

  // Media state
  bool _isTextMode = false;
  bool _isVideoMode = false;
  String? _effectiveMediaPath;
  Color _textCardColor = AppColors.questBlue;

  bool _isVideo(String path) {
    if (_isVideoMode) return true;
    final lowerPath = path.toLowerCase();
    return lowerPath.endsWith('.mp4') ||
        lowerPath.endsWith('.mov') ||
        lowerPath.endsWith('.avi') ||
        lowerPath.endsWith('.mkv') ||
        lowerPath.endsWith('.webm') ||
        (lowerPath.startsWith('blob:') && _isVideoMode);
  }

  bool get _isCurrentVideo =>
      _isVideoMode || (_effectiveMediaPath != null && _isVideo(_effectiveMediaPath!));

  CreateSubmissionPayload get _effectivePayload {
    if (widget.payload != null) {
      return widget.payload!.copyWith(
        overlayCaption: _captionController.text.isNotEmpty
            ? _captionController.text
            : widget.payload!.overlayCaption,
      );
    }
    return CreateSubmissionPayload(
      mediaType: _isCurrentVideo ? CreateMediaType.video : CreateMediaType.image,
      mediaPath: _effectiveMediaPath,
      textContent: _isTextMode ? _captionController.text : null,
      textBackgroundColor: _textCardColor,
    );
  }

  @override
  void initState() {
    super.initState();

    if (widget.payload != null) {
      if (widget.payload!.isText) {
        _isTextMode = true;
        _textCardColor = widget.payload!.textBackgroundColor ?? AppColors.questBlue;
        _captionController.text = widget.payload!.textContent ?? '';
      } else {
        _effectiveMediaPath = widget.payload!.effectiveUploadPath;
        _isVideoMode = widget.payload!.isVideo;
        if (widget.payload!.overlayCaption != null &&
            widget.payload!.overlayCaption!.isNotEmpty) {
          _captionController.text = widget.payload!.overlayCaption!;
        }
      }
    } else if (widget.mediaPath != null) {
      _effectiveMediaPath = widget.mediaPath;
      _isVideoMode = _isVideo(widget.mediaPath!);
    }
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  void _showQuestPicker() {
    final userState = ref.read(userProvider).value;
    final quests = userState?.dailyQuests ?? [];
    QuestPickerSheet.show(
      context: context,
      quests: quests,
      selectedQuest: _selectedQuest,
      onSelectQuest: (quest) => setState(() => _selectedQuest = quest),
    );
  }

  void _showCommunityPicker() {
    final communitiesAsync = ref.read(communitiesProvider);
    final communities = communitiesAsync.value?.communities ?? [];
    CommunityPickerSheet.show(
      context: context,
      communities: communities,
      selectedCommunity: _selectedCommunity,
      onSelectCommunity: (comm) => setState(() {
        _selectedCommunity = comm;
        _shareToCommunities = comm != null;
      }),
    );
  }

  void _showTagPeoplePicker() {
    TagPeoplePickerSheet.show(
      context: context,
      taggedUsers: _taggedUsers,
      onChanged: () => setState(() {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: context.colors.textPrimary),
          onPressed: () {
            HapticFeedback.lightImpact();
            context.pop();
          },
        ),
        title: Text(
          'Share Experience',
          style: TextStyle(
            color: context.colors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Media Summary Thumbnail Card
            ShareMediaThumbnailCard(
              payload: _effectivePayload,
              onEdit: () {
                HapticFeedback.lightImpact();
                context.pop();
              },
            ),
            const SizedBox(height: 16),

            // 2. Active Quest Proof Banner
            GestureDetector(
              onTap: _showQuestPicker,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: _selectedQuest != null
                      ? AppColors.gold.withValues(alpha: 0.12)
                      : context.colors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _selectedQuest != null
                        ? AppColors.gold
                        : context.colors.border,
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        LucideIcons.award,
                        color: AppColors.gold,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selectedQuest != null
                                ? 'Linked to: ${_selectedQuest!.title}'
                                : 'Link to Active Quest (Proof-of-Action)',
                            style: TextStyle(
                              color: context.colors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _selectedQuest != null
                                ? 'Verified participant reward: +${_selectedQuest!.xp} XP'
                                : 'Earn XP towards your season level upon verification',
                            style: TextStyle(
                              color: _selectedQuest != null
                                  ? AppColors.gold
                                  : context.colors.textMuted,
                              fontSize: 11,
                              fontWeight: _selectedQuest != null
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 14,
                      color: context.colors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 3. Caption input
            TextField(
              textCapitalization: TextCapitalization.sentences,
              controller: _captionController,
              maxLines: 3,
              style: TextStyle(color: context.colors.textPrimary),
              decoration: InputDecoration(
                hintText: _isTextMode
                    ? 'Add further context or notes…'
                    : 'Describe your real-world experience…',
                hintStyle: TextStyle(color: context.colors.textMuted),
                filled: true,
                fillColor: context.colors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.colors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.colors.border),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 4. Tag People & Tag Community
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: context.colors.questBlue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(LucideIcons.userPlus, color: context.colors.questBlue),
              ),
              title: Text(
                'Tag People',
                style: TextStyle(
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                _taggedUsers.isEmpty
                    ? 'Mention collaborators or explorers'
                    : _taggedUsers.map((u) => '@$u').join(', '),
                style: TextStyle(
                  color: _taggedUsers.isEmpty
                      ? context.colors.textMuted
                      : context.colors.questBlue,
                  fontSize: 12,
                ),
              ),
              trailing: Icon(
                LucideIcons.chevronRight,
                size: 14,
                color: context.colors.textMuted,
              ),
              onTap: _showTagPeoplePicker,
            ),
            Divider(color: context.colors.border.withValues(alpha: 0.4), height: 1),

            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (_selectedCommunity?.accentColor ?? context.colors.emerald)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _selectedCommunity?.icon ?? LucideIcons.users,
                  color: _selectedCommunity?.accentColor ?? context.colors.emerald,
                ),
              ),
              title: Text(
                'Target Community',
                style: TextStyle(
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                _selectedCommunity != null
                    ? '${_selectedCommunity!.name} • ${_selectedCommunity!.memberCount} members'
                    : 'Tap to select guild / community channel',
                style: TextStyle(
                  color: _selectedCommunity != null
                      ? context.colors.questBlue
                      : context.colors.textMuted,
                  fontSize: 12,
                ),
              ),
              trailing: Icon(
                LucideIcons.chevronRight,
                size: 14,
                color: context.colors.textMuted,
              ),
              onTap: _showCommunityPicker,
            ),

            const SizedBox(height: 24),

            // 5. Publish Destinations Segmented Selector
            Text(
              'Publish Destinations',
              style: TextStyle(
                color: context.colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),

            PublishDestinationsSelector(
              shareToStory: _shareToStory,
              shareToFeed: _shareToFeed,
              shareToCommunities: _shareToCommunities,
              communityName: _selectedCommunity?.name,
              onToggleStory: () => setState(() => _shareToStory = !_shareToStory),
              onToggleFeed: () => setState(() => _shareToFeed = !_shareToFeed),
              onToggleCommunities: () {
                setState(() => _shareToCommunities = !_shareToCommunities);
                if (_shareToCommunities && _selectedCommunity == null) {
                  _showCommunityPicker();
                }
              },
            ),

            const SizedBox(height: 36),

            // 6. Share Action Button with Inline Progress
            if (_isUploading)
              Column(
                children: [
                  LinearProgressIndicator(
                    backgroundColor: context.colors.surface,
                    valueColor: AlwaysStoppedAnimation<Color>(context.colors.questBlue),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _uploadStatus,
                    style: TextStyle(
                      color: context.colors.textMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.questBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _isUploading
                    ? null
                    : () async {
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
                        setState(() {
                          _isUploading = true;
                          _uploadStatus = _isTextMode
                              ? 'Publishing text insight…'
                              : 'Preparing media…';
                          _usedFallback = false;
                        });

                        void updateStatus(String msg) {
                          if (mounted) setState(() => _uploadStatus = msg);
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
                          setState(() {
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
                            setState(() {
                              _isUploading = false;
                            });
                          }
                        }
                      },
                child: Text(
                  _selectedQuest != null
                      ? 'Publish & Verify Quest (+${_selectedQuest!.xp} XP)'
                      : 'Share Experience Now',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
