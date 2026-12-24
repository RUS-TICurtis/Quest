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

part 'parts/share_experience_body_part.dart';
part 'parts/share_experience_publish_part.dart';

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
  void _updateState(VoidCallback fn) => setState(fn);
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
        if (widget.payload!.bottomCaption != null &&
            widget.payload!.bottomCaption!.isNotEmpty) {
          _captionController.text = widget.payload!.bottomCaption!;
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
          tooltip: 'Back',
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
      body: _buildShareBody(context),
    );
  }
}
