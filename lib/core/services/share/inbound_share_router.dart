import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/services/share/app_share_bridge.dart';
import 'package:quest/core/services/share/inbound_share_controller.dart';
import 'package:quest/core/widgets/inbound_send_to_sheet.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';

/// Routes an [InboundSharePayload] into the appropriate Quest destination,
/// enforcing member access and surfacing user-friendly skip/oversize notices.
Future<void> dispatchInboundShare({
  required BuildContext context,
  required WidgetRef ref,
  required GoRouter router,
  required InboundSharePayload payload,
  required GlobalKey<ScaffoldMessengerState> messengerKey,
}) async {
  final notifier = ref.read(inboundShareProvider.notifier);
  final auth = ref.read(authProvider);

  // Guest / signed-out gate: hold payload in memory and prompt sign-in.
  if (auth.accessLevel != AccessLevel.member) {
    notifier.deferForAuth(payload);
    messengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text('Sign in to finish sharing to Quest'),
        duration: Duration(seconds: 3),
      ),
    );
    router.go('/login');
    return;
  }

  // Inform user if any files exceeded the 50 MB or 10-file limit.
  if (payload.hasSkippedFiles) {
    final msg = payload.skippedOversizeCount > 0
        ? 'Some files were skipped (50 MB max per file)'
        : 'Only the first 10 files were attached';
    messengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  if (payload.isEmpty) {
    notifier.markHandled(clearCache: true);
    return;
  }

  // Direct Share shortcut: jump straight to the target chat.
  if (payload.directChatId != null && payload.directChatId!.isNotEmpty) {
    final chatId = payload.directChatId!;
    notifier.markHandled();
    router.push('/connect/$chatId');
    if (context.mounted) {
      await InboundSendToSheet.show(
        context: context,
        payload: payload,
        preselectedChatId: chatId,
      );
    }
    return;
  }

  switch (payload.target) {
    case ShareDestination.story:
      notifier.markHandled();
      final firstMedia = payload.files.isNotEmpty ? payload.files.first : null;
      if (firstMedia != null && (firstMedia.isImage || firstMedia.isVideo)) {
        final submission = CreateSubmissionPayload(
          mediaType: firstMedia.isVideo
              ? CreateMediaType.video
              : CreateMediaType.image,
          mediaPath: firstMedia.path,
          bottomCaption: payload.text,
        );
        router.push('/edit-media', extra: submission);
      } else {
        router.push('/create-story');
      }
      return;

    case ShareDestination.post:
      notifier.markHandled();
      final firstMedia = payload.files.isNotEmpty ? payload.files.first : null;
      if (firstMedia != null) {
        final submission = CreateSubmissionPayload(
          mediaType: firstMedia.isVideo
              ? CreateMediaType.video
              : CreateMediaType.image,
          mediaPath: firstMedia.path,
          bottomCaption: payload.text,
        );
        router.push('/share-experience', extra: submission);
      } else {
        final submission = CreateSubmissionPayload(
          mediaType: CreateMediaType.text,
          textContent: payload.text,
        );
        router.push('/share-experience', extra: submission);
      }
      return;

    case ShareDestination.chat:
      notifier.markHandled();
      if (context.mounted) {
        await InboundSendToSheet.show(context: context, payload: payload);
      }
      return;
  }
}
