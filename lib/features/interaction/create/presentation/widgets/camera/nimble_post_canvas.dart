import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nimble_story_designer/nimble_story_designer.dart' as nimble;
import 'package:provider/provider.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/create/presentation/widgets/sheets/create_media_picker_sheet.dart';
import 'package:quest/features/interaction/messaging/data/klipy_service.dart';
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
  final GlobalKey<NavigatorState>? navigatorKey;
  final VoidCallback? onClose;
  final ValueChanged<bool>? onTextEditingChanged;

  const NimblePostCanvas({
    super.key,
    this.ownUserName,
    this.ownUserUsername,
    this.ownUserAvatar,
    this.navigatorKey,
    this.onClose,
    this.onTextEditingChanged,
  });

  @override
  State<NimblePostCanvas> createState() => _NimblePostCanvasState();
}

class _NimblePostCanvasState extends State<NimblePostCanvas> {
  final KlipyService _klipyService = KlipyService();
  late final nimble.StoryController _controller = nimble.StoryController(
    onUpload: _handleUpload,
    onFetchStickers: _fetchKlipyStickers,
  );

  Future<List<String>> _fetchKlipyStickers() async {
    final items = await _klipyService.getTrending(stickers: true);
    return items
        .map((item) => item.mediaUrl)
        .where((url) => url.startsWith('https://'))
        .toList();
  }

  Future<List<String>> _searchKlipyStickers(String query) async {
    final items = await _klipyService.search(query, stickers: true);
    return items
        .map((item) => item.mediaUrl)
        .where((url) => url.startsWith('https://'))
        .toList();
  }

  Future<String?> _pickGalleryImage(BuildContext ctx) async {
    final picked = await CreateMediaPickerSheet.show(ctx, photosOnly: true);
    if (picked == null || picked.isVideo) return null;
    return picked.path;
  }

  Future<String?> _handleUpload(nimble.StoryUploadData data) async {
    final exportedPath = data.imageFilePath?.trim();
    if (exportedPath == null || exportedPath.isEmpty) return null;

    final payload = CreateSubmissionPayload(
      mediaType: CreateMediaType.image,
      mediaPath: exportedPath,
    );

    final rootContext = context;
    if (!mounted || !rootContext.mounted) return null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && rootContext.mounted) {
        rootContext.push('/share-experience', extra: payload);
      }
    });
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
        key: widget.navigatorKey,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => nimble.StoryCreatorScreen(
            ownUserId: user?.id ?? '',
            ownUserName:
                widget.ownUserName ?? user?.email?.split('@').first ?? 'You',
            ownUserUsername:
                widget.ownUserUsername ??
                user?.email?.split('@').first ??
                'you',
            ownUserAvatar: widget.ownUserAvatar,
            isPremium: true,
            onClose: widget.onClose,
            onSearchProfiles: NimbleStoryAdapter.searchProfiles,
            onSearchUsers: NimbleStoryAdapter.searchProfiles,
            onGetInitialProfiles: () => NimbleStoryAdapter.searchProfiles(''),
            onPickGalleryImage: _pickGalleryImage,
            onSearchStickers: _searchKlipyStickers,
            onTextEditingChanged: widget.onTextEditingChanged,
            bottomBarExtraPadding: 58,
          ),
        ),
      ),
    );
  }
}
