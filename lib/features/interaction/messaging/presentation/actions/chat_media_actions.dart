import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/media/media_purpose.dart';
import 'package:quest/core/media/media_service_gateway.dart';
import 'package:quest/core/media/r2_file_service.dart';
import 'package:quest/core/services/desktop_permission_helper.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_message_metadata.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/round_video_capture_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/chat_attachment_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/create_poll_dialog.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/hybrid_attachment_sheet.dart';
import 'package:quest/features/world/radar/presentation/widgets/map_location_picker_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChatMediaActions {
  final BuildContext context;
  final WidgetRef ref;
  final String threadId;
  final ValueChanged<bool> onUploadingChanged;
  final VoidCallback scrollToBottom;

  const ChatMediaActions({
    required this.context,
    required this.ref,
    required this.threadId,
    required this.onUploadingChanged,
    required this.scrollToBottom,
  });

  void openAttachmentSheet() {
    ChatAttachmentSheet.show(
      context: context,
      onOpenCamera: captureFromCamera,
      onPickGallery: showMediaPickerOptions,
      onPickFile: pickAndSendDocument,
      onShareLocation: shareCurrentLocation,
      onCreatePoll: showCreatePollDialog,
      onShareProfile: shareProfileCard,
      onSendMedia: sendMediaBatch,
    );
  }

  Future<void> captureFromCamera() async {
    final picker = ImagePicker();
    try {
      final source = DesktopPermissionHelper.isDesktop
          ? ImageSource.gallery
          : ImageSource.camera;
      final file = await picker.pickImage(
        source: source,
        imageQuality: 88,
      );
      if (file == null || !context.mounted) return;
      await sendMediaBatch(
        HybridMediaSelectionPayload(
          items: [SelectedChatMedia(path: file.path, isVideo: false)],
          caption: '',
          isHd: false,
          isSpoiler: false,
          isViewOnce: false,
        ),
      );
    } catch (error) {
      debugPrint('[ChatScreen] Camera capture error: $error');
    }
  }

  Future<void> sendMediaBatch(HybridMediaSelectionPayload payload) async {
    if (payload.items.isEmpty) return;
    onUploadingChanged(true);
    var sentCount = 0;

    try {
      for (var index = 0; index < payload.items.length; index++) {
        final item = payload.items[index];
        String? uploadedUrl;
        if (!item.isVideo) {
          uploadedUrl = await MediaServiceGateway.uploadImage(
            File(item.path),
            MediaPurpose.chat,
          );
        } else {
          final result = await MediaServiceGateway.uploadVideo(
            File(item.path),
            MediaPurpose.chat,
          );
          uploadedUrl = result?.url;
        }
        if (uploadedUrl == null || uploadedUrl.isEmpty) continue;

        final caption = index == 0 && payload.caption.isNotEmpty
            ? payload.caption
            : '';
        await ref
            .read(chatProvider.notifier)
            .sendMessage(
              threadId: threadId,
              text: caption,
              type: item.isVideo ? MessageType.video : MessageType.image,
              mediaUrl: uploadedUrl,
              metadata: ChatMessageMetadata(
                isHd: payload.isHd,
                isSpoiler: payload.isSpoiler,
                isViewOnce: payload.isViewOnce && payload.items.length == 1,
              ),
            );
        sentCount++;
      }

      if (context.mounted) {
        onUploadingChanged(false);
        if (sentCount > 0) {
          scrollToBottom();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Media upload failed. Please try again.'),
            ),
          );
        }
      }
    } catch (error) {
      debugPrint('[ChatScreen] Batch media upload error: $error');
      if (context.mounted) onUploadingChanged(false);
    }
  }

  Future<void> pickAndSendDocument() async {
    try {
      final pickedFiles = await FilePicker.pickFiles();
      if (pickedFiles.isEmpty) return;
      final picked = pickedFiles.first;
      final path = picked.path;
      if (path == null || path.isEmpty) return;

      onUploadingChanged(true);
      final file = File(path);
      final fileLength = await file.length();

      // Primary: Cloudflare R2 organized by roomId (DMs, groups, channels, communities)
      String? publicUrl;
      final r2Result = await R2FileService.uploadRoomFile(
        roomId: threadId,
        file: file,
        fileName: picked.name,
      );
      if (r2Result != null) {
        publicUrl = r2Result.url;
      } else {
        // Fallback while R2 secrets are being provisioned
        final safeName = picked.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
        final storagePath =
            'rooms/$threadId/${DateTime.now().millisecondsSinceEpoch}_$safeName';
        for (final bucket in const ['chat-media', 'gallery']) {
          try {
            await Supabase.instance.client.storage
                .from(bucket)
                .upload(storagePath, file);
            publicUrl = Supabase.instance.client.storage
                .from(bucket)
                .getPublicUrl(storagePath);
            break;
          } catch (_) {}
        }
      }

      if (publicUrl != null && context.mounted) {
        await ref
            .read(chatProvider.notifier)
            .sendMessage(
              threadId: threadId,
              text: picked.name,
              type: MessageType.file,
              mediaUrl: publicUrl,
              fileName: picked.name,
              fileSize: fileLength,
            );
        scrollToBottom();
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not upload file.')),
        );
      }
    } catch (error) {
      debugPrint('[ChatScreen] Document pick error: $error');
    } finally {
      if (context.mounted) onUploadingChanged(false);
    }
  }

  static const Set<String> _imageExtensions = {
    'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'heif', 'bmp',
  };
  static const Set<String> _videoExtensions = {
    'mp4', 'mov', 'mkv', 'webm', 'avi', 'm4v',
  };

  /// Handles files dragged and dropped onto the desktop chat window.
  /// When [asFile] is false, photos & videos route through media compression;
  /// when [asFile] is true (or for non-media files), uploads full quality to R2.
  Future<void> sendDroppedFiles({
    required List<File> files,
    required bool asFile,
  }) async {
    if (files.isEmpty) return;
    onUploadingChanged(true);
    var failedCount = 0;
    try {
      for (final file in files) {
        if (!file.existsSync()) continue;
        final fileName = file.uri.pathSegments.isNotEmpty
            ? file.uri.pathSegments.last
            : file.path.split(Platform.pathSeparator).last;
        final ext = fileName.contains('.')
            ? fileName.split('.').last.toLowerCase()
            : '';

        if (!asFile && _imageExtensions.contains(ext)) {
          final url = await MediaServiceGateway.uploadImage(
            file,
            MediaPurpose.chat,
          );
          if (url != null && url.isNotEmpty && context.mounted) {
            await ref.read(chatProvider.notifier).sendMessage(
                  threadId: threadId,
                  text: '',
                  type: MessageType.image,
                  mediaUrl: url,
                );
            continue;
          }
          failedCount++;
          continue;
        }

        if (!asFile && _videoExtensions.contains(ext)) {
          final result = await MediaServiceGateway.uploadVideo(
            file,
            MediaPurpose.chat,
          );
          final url = result?.url;
          if (url != null && url.isNotEmpty && context.mounted) {
            await ref.read(chatProvider.notifier).sendMessage(
                  threadId: threadId,
                  text: '',
                  type: MessageType.video,
                  mediaUrl: url,
                );
            continue;
          }
          failedCount++;
          continue;
        }

        final fileLength = await file.length();
        String? publicUrl;
        final r2Result = await R2FileService.uploadRoomFile(
          roomId: threadId,
          file: file,
          fileName: fileName,
        );
        if (r2Result != null) {
          publicUrl = r2Result.url;
        } else {
          final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
          final storagePath =
              'rooms/$threadId/${DateTime.now().millisecondsSinceEpoch}_$safeName';
          for (final bucket in const ['chat-media', 'gallery']) {
            try {
              await Supabase.instance.client.storage
                  .from(bucket)
                  .upload(storagePath, file);
              publicUrl = Supabase.instance.client.storage
                  .from(bucket)
                  .getPublicUrl(storagePath);
              break;
            } catch (_) {}
          }
        }

        if (publicUrl != null && context.mounted) {
          await ref.read(chatProvider.notifier).sendMessage(
                threadId: threadId,
                text: fileName,
                type: MessageType.file,
                mediaUrl: publicUrl,
                fileName: fileName,
                fileSize: fileLength,
              );
        } else {
          failedCount++;
        }
      }

      if (context.mounted) {
        scrollToBottom();
        if (failedCount > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                failedCount == 1
                    ? "Couldn't upload file. Tap to retry."
                    : "Couldn't upload $failedCount files.",
              ),
            ),
          );
        }
      }
    } catch (error) {
      debugPrint('[ChatScreen] Desktop drop upload error: $error');
    } finally {
      if (context.mounted) onUploadingChanged(false);
    }
  }

  Future<void> shareCurrentLocation() async {
    final picked = await MapLocationPickerSheet.show(
      context,
      title: 'Share Location',
      confirmLabel: 'Send Location Pin',
    );
    if (picked == null || !context.mounted) return;
    await ref
        .read(chatProvider.notifier)
        .sendLocationPin(
          threadId,
          lat: picked.lat,
          lng: picked.lng,
          label: picked.label,
        );
    scrollToBottom();
  }

  Future<void> shareProfileCard() async {
    final threads = ref.read(chatProvider).value?.threads ?? const [];
    final candidates = threads
        .where(
          (thread) =>
              !thread.isGroup &&
              !thread.isChannel &&
              !thread.isAiCoach &&
              thread.otherUserId != null,
        )
        .toList();
    if (!context.mounted) return;

    if (candidates.isEmpty) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        await ref
            .read(chatProvider.notifier)
            .sendProfileCard(
              threadId,
              userId: user.id,
              name: user.email?.split('@').first ?? 'Explorer',
            );
        scrollToBottom();
      }
      return;
    }

    final colors = context.colors;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 12),
          itemCount: candidates.length,
          itemBuilder: (_, index) {
            final candidate = candidates[index];
            return ListTile(
              leading: AppAvatar(
                name: candidate.name,
                avatarUrl: candidate.avatarUrl,
                radius: 20,
              ),
              title: Text(
                candidate.name,
                style: TextStyle(color: colors.textPrimary),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                ref
                    .read(chatProvider.notifier)
                    .sendProfileCard(
                      threadId,
                      userId: candidate.otherUserId!,
                      name: candidate.name,
                      avatarUrl: candidate.avatarUrl,
                    );
                scrollToBottom();
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> recordAndSendRoundVideo() async {
    final result = await RoundVideoCaptureOverlay.show(context);
    if (result == null || !context.mounted) return;
    onUploadingChanged(true);
    try {
      final uploaded = await MediaServiceGateway.uploadVideo(
        File(result.filePath),
        MediaPurpose.chat,
      );
      if (uploaded != null && uploaded.url.isNotEmpty) {
        await ref
            .read(chatProvider.notifier)
            .sendMessage(
              threadId: threadId,
              text: '🎥 Video note',
              type: MessageType.roundVideo,
              mediaUrl: uploaded.url,
              voiceDurationSeconds: result.durationSeconds,
              metadata: const ChatMessageMetadata(isRoundVideo: true),
            );
        scrollToBottom();
      }
    } finally {
      if (context.mounted) onUploadingChanged(false);
    }
  }

  void showMediaPickerOptions() {
    final colors = context.colors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(LucideIcons.image, color: colors.questBlue),
              title: Text(
                'Send Photo',
                style: TextStyle(color: colors.textPrimary),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                pickAndSendMedia(isVideo: false);
              },
            ),
            ListTile(
              leading: Icon(LucideIcons.video, color: colors.questBlue),
              title: Text(
                'Send Video',
                style: TextStyle(color: colors.textPrimary),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                pickAndSendMedia(isVideo: true);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> pickAndSendMedia({required bool isVideo}) async {
    final picker = ImagePicker();
    try {
      final file = isVideo
          ? await picker.pickVideo(source: ImageSource.gallery)
          : await picker.pickImage(source: ImageSource.gallery);
      if (file == null) return;

      onUploadingChanged(true);
      String? uploadedUrl;
      if (!isVideo) {
        uploadedUrl = await MediaServiceGateway.uploadImage(
          File(file.path),
          MediaPurpose.chat,
        );
      } else {
        final result = await MediaServiceGateway.uploadVideo(
          File(file.path),
          MediaPurpose.chat,
        );
        uploadedUrl = result?.url;
      }

      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        if (context.mounted) {
          onUploadingChanged(false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Media upload failed. Please try again.'),
            ),
          );
        }
        return;
      }
      await ref
          .read(chatProvider.notifier)
          .sendMessage(
            threadId: threadId,
            text: '',
            type: isVideo ? MessageType.video : MessageType.image,
            mediaUrl: uploadedUrl,
          );

      if (context.mounted) {
        onUploadingChanged(false);
        scrollToBottom();
      }
    } catch (error) {
      debugPrint('[ChatScreen] Media upload error: $error');
      if (context.mounted) {
        onUploadingChanged(false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to send media: $error')));
      }
    }
  }

  void showCreatePollDialog() {
    CreatePollDialog.show(
      context: context,
      onCreate: (question, firstOption, secondOption) {
        ref
            .read(chatProvider.notifier)
            .sendMessage(
              threadId: threadId,
              text: question,
              type: MessageType.poll,
              pollData: PollData(
                question: question,
                options: [
                  PollOption(id: 'opt_1', title: firstOption),
                  PollOption(id: 'opt_2', title: secondOption),
                ],
              ),
            );
        scrollToBottom();
      },
    );
  }
}
