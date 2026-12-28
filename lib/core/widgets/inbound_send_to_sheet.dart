import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/share/app_share_bridge.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Multi-select "Send To..." bottom sheet for inbound Android shares.
///
/// Supports inline captions, tap-to-edit for images/videos via `/edit-media`,
/// and automatic temporary cache cleanup after send or dismissal.
class InboundSendToSheet extends ConsumerStatefulWidget {
  final InboundSharePayload payload;
  final String? preselectedChatId;

  const InboundSendToSheet({
    super.key,
    required this.payload,
    this.preselectedChatId,
  });

  static Future<void> show({
    required BuildContext context,
    required InboundSharePayload payload,
    String? preselectedChatId,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => InboundSendToSheet(
        payload: payload,
        preselectedChatId: preselectedChatId,
      ),
    );
  }

  @override
  ConsumerState<InboundSendToSheet> createState() => _InboundSendToSheetState();
}

class _InboundSendToSheetState extends ConsumerState<InboundSendToSheet> {
  final Set<String> _selectedIds = {};
  late final TextEditingController _captionController;
  bool _sending = false;
  bool _sent = false;
  bool _handedOffToEditor = false;

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController(text: widget.payload.text ?? '');
    if (widget.preselectedChatId != null &&
        widget.preselectedChatId!.isNotEmpty) {
      _selectedIds.add(widget.preselectedChatId!);
    }
  }

  @override
  void dispose() {
    _captionController.dispose();
    if (!_handedOffToEditor && !_sent) {
      unawaited(AppShareBridge.clearInboundCache());
    }
    super.dispose();
  }

  SharedMediaFile? get _editableMedia {
    for (final file in widget.payload.files) {
      if (file.isImage || file.isVideo) return file;
    }
    return null;
  }

  Future<void> _sendToSelected(
    List<({String id, String name, String? avatar})> targets,
  ) async {
    if (_sending || targets.isEmpty) return;
    setState(() => _sending = true);
    HapticFeedback.mediumImpact();

    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final emerald = context.colors.emerald;
    final chatNotifier = ref.read(chatProvider.notifier);
    final caption = _captionController.text.trim();
    final files = widget.payload.files;

    try {
      for (final target in targets) {
        if (files.isEmpty) {
          if (caption.isNotEmpty) {
            await chatNotifier.sendMessage(
              threadId: target.id,
              text: caption,
            );
          }
        } else {
          for (var i = 0; i < files.length; i++) {
            final file = files[i];
            final type = file.isImage
                ? MessageType.image
                : file.isVideo
                    ? MessageType.video
                    : MessageType.file;
            await chatNotifier.sendMessage(
              threadId: target.id,
              text: i == 0 ? caption : '',
              type: type,
              mediaUrl: file.path,
            );
          }
        }
      }

      _sent = true;
      if (!mounted) return;
      Navigator.pop(context);

      final label = targets.length == 1
          ? 'Sent to ${targets.first.name}'
          : 'Sent to ${targets.length} chats';
      messenger.showSnackBar(
        SnackBar(
          content: Text(label),
          backgroundColor: emerald,
          duration: const Duration(seconds: 3),
          action: targets.length == 1
              ? SnackBarAction(
                  label: 'Open',
                  textColor: Colors.white,
                  onPressed: () => router.push('/connect/${targets.first.id}'),
                )
              : null,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  void _openMediaEditor(SharedMediaFile media) {
    _handedOffToEditor = true;
    final router = GoRouter.of(context);
    final caption = _captionController.text.trim();
    Navigator.pop(context);
    HapticFeedback.lightImpact();
    router.push(
      '/edit-media',
      extra: CreateSubmissionPayload(
        mediaType:
            media.isVideo ? CreateMediaType.video : CreateMediaType.image,
        mediaPath: media.path,
        bottomCaption: caption.isNotEmpty ? caption : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider).value;
    final localDb = ref.read(localDatabaseProvider);
    final localRooms = localDb.allChatRooms.toList();

    final List<({String id, String name, String? avatar})> chatTargets = [];
    if (chatState != null) {
      for (final t in chatState.threads) {
        if (!t.isAiCoach && !chatTargets.any((item) => item.id == t.id)) {
          chatTargets.add((id: t.id, name: t.name, avatar: t.avatarUrl));
        }
      }
    }
    for (final r in localRooms) {
      if (!r.isAiCoach && !chatTargets.any((item) => item.id == r.roomId)) {
        chatTargets.add((id: r.roomId, name: r.name, avatar: r.avatarUrl));
      }
    }

    final editable = _editableMedia;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: context.colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Send to',
                        style: TextStyle(
                          color: context.colors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _summaryLabel(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.colors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (editable != null)
                  TextButton.icon(
                    onPressed: () => _openMediaEditor(editable),
                    icon: const Icon(LucideIcons.pencil, size: 15),
                    label: const Text('Edit'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (chatTargets.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No chats available yet.',
                  style: TextStyle(
                    color: context.colors.textSecondary,
                    fontSize: 13.5,
                  ),
                ),
              )
            else
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: chatTargets.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (context, index) {
                    final target = chatTargets[index];
                    final isSelected = _selectedIds.contains(target.id);
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          if (isSelected) {
                            _selectedIds.remove(target.id);
                          } else {
                            _selectedIds.add(target.id);
                          }
                        });
                      },
                      child: SizedBox(
                        width: 68,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected
                                          ? context.colors.questBlue
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: AppAvatar(
                                    name: target.name,
                                    avatarUrl: target.avatar,
                                    radius: 24,
                                  ),
                                ),
                                if (isSelected)
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        color: context.colors.questBlue,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        LucideIcons.check,
                                        size: 12,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              target.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: context.colors.textPrimary,
                                fontSize: 11.5,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _captionController,
              maxLines: 2,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Add a caption...',
                filled: true,
                fillColor: context.colors.border.withValues(alpha: 0.25),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.colors.questBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: (_selectedIds.isEmpty || _sending)
                    ? null
                    : () {
                        final selected = chatTargets
                            .where((t) => _selectedIds.contains(t.id))
                            .toList();
                        _sendToSelected(selected);
                      },
                child: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _selectedIds.isEmpty
                            ? 'Select a chat'
                            : 'Send (${_selectedIds.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _summaryLabel() {
    final count = widget.payload.files.length;
    if (count == 1) return widget.payload.files.first.name;
    if (count > 1) return '$count items attached';
    return widget.payload.text ?? 'Shared message';
  }
}
