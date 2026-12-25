import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/desktop_permission_helper.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Circular avatar picker for Groups, Forums, and Channels.
/// Uses `image_picker` (Camera or Gallery) with fallback icon styling.
class ContainerAvatarPicker extends StatelessWidget {
  final String? localImagePath;
  final ValueChanged<String?> onImagePicked;
  final IconData fallbackIcon;
  final double size;
  final Color? accentColor;

  const ContainerAvatarPicker({
    super.key,
    required this.localImagePath,
    required this.onImagePicked,
    this.fallbackIcon = LucideIcons.camera,
    this.size = 64,
    this.accentColor,
  });

  Future<void> _pickImage(BuildContext context, ImageSource source) async {
    try {
      final effectiveSource =
          DesktopPermissionHelper.isDesktop && source == ImageSource.camera
              ? ImageSource.gallery
              : source;
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: effectiveSource,
        maxWidth: 1440,
        maxHeight: 1440,
        imageQuality: 90,
      );
      if (file == null) return;

      String finalPath = file.path;
      // Crop to 1:1 circle on supported platforms (Android, iOS, Web).
      if (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) {
        if (!context.mounted) return;
        final colors = context.colors;
        try {
          final cropped = await ImageCropper().cropImage(
            sourcePath: file.path,
            aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
            compressQuality: 88,
            uiSettings: [
              AndroidUiSettings(
                toolbarTitle: 'Crop Photo',
                toolbarColor: colors.surface,
                toolbarWidgetColor: colors.textPrimary,
                activeControlsWidgetColor: colors.questBlue,
                backgroundColor: colors.background,
                cropStyle: CropStyle.circle,
                initAspectRatio: CropAspectRatioPreset.square,
                lockAspectRatio: true,
              ),
              IOSUiSettings(
                title: 'Crop Photo',
                cropStyle: CropStyle.circle,
                aspectRatioLockEnabled: true,
                resetAspectRatioEnabled: false,
              ),
              WebUiSettings(context: context),
            ],
          );
          if (cropped == null) return; // User canceled cropping
          finalPath = cropped.path;
        } catch (cropErr) {
          debugPrint('[ContainerAvatarPicker] cropImage fallback: $cropErr');
        }
      }

      HapticFeedback.selectionClick();
      onImagePicked(finalPath);
    } catch (e) {
      debugPrint('[ContainerAvatarPicker] pickImage error: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't choose photo. Try again.")),
        );
      }
    }
  }

  void _showSourceSheet(BuildContext context) {
    final colors = context.colors;
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!DesktopPermissionHelper.isDesktop)
                ListTile(
                  leading: Icon(LucideIcons.camera, color: colors.questBlue),
                  title: Text(
                    'Take photo',
                    style: TextStyle(color: colors.textPrimary),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickImage(context, ImageSource.camera);
                  },
                ),
              ListTile(
                leading: Icon(LucideIcons.image, color: colors.questBlue),
                title: Text(
                  DesktopPermissionHelper.isDesktop
                      ? 'Choose photo'
                      : 'Choose from gallery',
                  style: TextStyle(color: colors.textPrimary),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _pickImage(context, ImageSource.gallery);
                },
              ),
              if (localImagePath != null)
                ListTile(
                  leading: Icon(LucideIcons.trash2, color: colors.crimson),
                  title: Text(
                    'Remove photo',
                    style: TextStyle(color: colors.crimson),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    HapticFeedback.selectionClick();
                    onImagePicked(null);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = accentColor ?? colors.questBlue;
    final hasImage = localImagePath != null && localImagePath!.isNotEmpty;

    return GestureDetector(
      onTap: () => _showSourceSheet(context),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tint.withValues(alpha: 0.14),
              border: Border.all(
                color: hasImage ? tint : colors.border,
                width: hasImage ? 1.5 : 1.2,
              ),
            ),
            child: hasImage
                ? ClipOval(
                    child: (kIsWeb ||
                            localImagePath!.startsWith('http://') ||
                            localImagePath!.startsWith('https://'))
                        ? Image.network(
                            localImagePath!,
                            width: size,
                            height: size,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              fallbackIcon,
                              color: tint,
                              size: size * 0.42,
                            ),
                          )
                        : Image.file(
                            File(localImagePath!),
                            width: size,
                            height: size,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              fallbackIcon,
                              color: tint,
                              size: size * 0.42,
                            ),
                          ),
                  )
                : Icon(
                    fallbackIcon,
                    color: tint,
                    size: size * 0.42,
                  ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(4.5),
              decoration: BoxDecoration(
                color: tint,
                shape: BoxShape.circle,
                border: Border.all(color: colors.background, width: 2),
              ),
              child: const Icon(
                LucideIcons.plus,
                size: 11,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
