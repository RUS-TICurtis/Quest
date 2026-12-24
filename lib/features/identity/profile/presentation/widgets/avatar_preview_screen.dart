import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/desktop_permission_helper.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/identity/profile/presentation/widgets/avatar_cropper_dialog.dart';
import 'package:quest/features/identity/profile/presentation/widgets/avatar_source_modal.dart';

/// Full-screen profile picture viewer shown when tapping one's own avatar.
/// Includes @handle header, edit (pen) action -> source modal -> cropper, and share.
class AvatarPreviewScreen extends ConsumerStatefulWidget {
  const AvatarPreviewScreen({super.key});

  static Future<void> show(BuildContext context) {
    HapticFeedback.lightImpact();
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const AvatarPreviewScreen(),
      ),
    );
  }

  @override
  ConsumerState<AvatarPreviewScreen> createState() =>
      _AvatarPreviewScreenState();
}

class _AvatarPreviewScreenState extends ConsumerState<AvatarPreviewScreen> {
  bool _isUploading = false;

  Future<void> _handleEditTap(UserState user) async {
    final hasAvatar = user.avatarUrl != null && user.avatarUrl!.isNotEmpty;
    final action = await AvatarSourceModal.show(
      context,
      hasExistingAvatar: hasAvatar,
    );
    if (!mounted || action == null) return;

    if (action == AvatarSourceAction.remove) {
      setState(() => _isUploading = true);
      try {
        await ref
            .read(userProvider.notifier)
            .updateProfile(user.copyWith(avatarUrl: ''));
      } finally {
        if (mounted) setState(() => _isUploading = false);
      }
      return;
    }

    if (action == AvatarSourceAction.camera &&
        DesktopPermissionHelper.isDesktop) {
      await DesktopPermissionHelper.showPermissionDialog(
        context,
        type: DesktopPermissionType.camera,
        fallbackLabel: 'Choose from Computer',
        onFallbackAction: () => _pickAndApplyAvatar(user, ImageSource.gallery),
      );
      return;
    }

    await _pickAndApplyAvatar(
      user,
      action == AvatarSourceAction.camera
          ? ImageSource.camera
          : ImageSource.gallery,
    );
  }

  Future<void> _pickAndApplyAvatar(UserState user, ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      imageQuality: 90,
    );
    if (!mounted || picked == null) return;

    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    final cropped = await AvatarCropperDialog.show(context, imageBytes: bytes);
    if (!mounted || cropped == null) return;

    setState(() => _isUploading = true);
    try {
      await ref.read(userProvider.notifier).updateAvatarBytes(cropped);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Profile picture updated'),
            backgroundColor: context.colors.emerald,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update picture: $e'),
            backgroundColor: context.colors.crimson,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _handleShare(UserState user) async {
    HapticFeedback.selectionClick();
    final handle = (user.username != null && user.username!.isNotEmpty)
        ? '@${user.username}'
        : user.name;
    final textToCopy = (user.avatarUrl != null && user.avatarUrl!.isNotEmpty)
        ? user.avatarUrl!
        : handle;
    await Clipboard.setData(ClipboardData(text: textToCopy));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied $handle link to clipboard'),
        backgroundColor: context.colors.surface,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider).value ?? UserState.initial();
    final handle = (user.username != null && user.username!.isNotEmpty)
        ? '@${user.username}'
        : user.name;
    final hasAvatar = user.avatarUrl != null && user.avatarUrl!.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(LucideIcons.arrowLeft, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          handle,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Change profile picture',
            icon: const Icon(LucideIcons.pencil, color: Colors.white, size: 20),
            onPressed: _isUploading ? null : () => _handleEditTap(user),
          ),
          IconButton(
            tooltip: 'Share',
            icon: const Icon(LucideIcons.share2, color: Colors.white, size: 20),
            onPressed: () => _handleShare(user),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 1.0,
              maxScale: 4.0,
              child: hasAvatar
                  ? Image(
                      key: ValueKey(user.avatarUrl),
                      image: AppAvatar.cachedImageProvider(
                        user.avatarUrl!,
                        maxSize: 1024,
                      ),
                      fit: BoxFit.contain,
                      width: double.infinity,
                      height: double.infinity,
                    )
                  : CircleAvatar(
                      radius: 110,
                      backgroundColor: context.colors.surface,
                      child: Text(
                        user.initials.isNotEmpty ? user.initials : 'Q',
                        style: TextStyle(
                          color: context.colors.textPrimary,
                          fontSize: 64,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
            ),
          ),
          if (_isUploading)
            Container(
              color: Colors.black.withValues(alpha: 0.5),
              child: Center(
                child: CircularProgressIndicator(
                  color: context.colors.questBlue,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
