import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nimble_story_designer/nimble_story_designer.dart' as nimble;
import 'package:provider/provider.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/stories/data/nimble_story_adapter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Embedded `nimble_story_designer` canvas replacing Quest's legacy Post/Text
/// screen inside `CreateScreen`. Intercepts `StoryController.uploadStory()`
/// and routes the exported canvas straight into Quest's shared
/// `ShareExperienceScreen` (`/share-experience`) so both Stories and Create
/// share the exact same destination selector & background upload pipeline.
class NimblePostCanvas extends StatefulWidget {
  final String? ownUserName;
  final String? ownUserUsername;
  final String? ownUserAvatar;

  const NimblePostCanvas({
    super.key,
    this.ownUserName,
    this.ownUserUsername,
    this.ownUserAvatar,
  });

  @override
  State<NimblePostCanvas> createState() => _NimblePostCanvasState();
}

class _NimblePostCanvasState extends State<NimblePostCanvas> {
  late final nimble.StoryController _controller = nimble.StoryController(
    onUpload: _handleUpload,
  );

  Future<String?> _handleUpload(nimble.StoryUploadData data) async {
    final exportedPath = data.imageFilePath;
    final caption = (data.canvasData?['text'] as String?)?.trim();
    final hasImage = exportedPath != null && exportedPath.isNotEmpty;

    final payload = CreateSubmissionPayload(
      mediaType: hasImage ? CreateMediaType.image : CreateMediaType.text,
      mediaPath: hasImage ? exportedPath : null,
      textContent: hasImage ? null : (caption ?? ''),
      overlayCaption: caption,
    );

    final rootContext = context;
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && rootContext.mounted) {
          rootContext.push('/share-experience', extra: payload);
        }
      });
    }
    return 'routed';
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    return ChangeNotifierProvider<nimble.StoryController>.value(
      value: _controller,
      // Scoped nested Navigator prevents StoryCreatorScreen's internal
      // Navigator.pop() after upload from dismissing CreateScreen itself.
      child: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => nimble.StoryCreatorScreen(
            ownUserId: user?.id ?? '',
            ownUserName:
                widget.ownUserName ?? user?.email?.split('@').first ?? 'You',
            ownUserUsername:
                widget.ownUserUsername ?? user?.email?.split('@').first ?? 'you',
            ownUserAvatar: widget.ownUserAvatar,
            isPremium: true,
            onSearchProfiles: NimbleStoryAdapter.searchProfiles,
            onSearchUsers: NimbleStoryAdapter.searchProfiles,
            onGetInitialProfiles: () => NimbleStoryAdapter.searchProfiles(''),
          ),
        ),
      ),
    );
  }
}
