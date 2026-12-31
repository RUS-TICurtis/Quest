import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/services/share/app_share_bridge.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_message_metadata.dart';
import 'package:quest/core/storage/local_database_service.dart';

class InAppShareSheet extends ConsumerStatefulWidget {
  final String title;
  final String subtitle;
  final String? thumbnailUrl;
  final String shareUrl;
  final String? authorName;
  final String? authorAvatarUrl;
  final VoidCallback? onShared;

  const InAppShareSheet({
    super.key,
    required this.title,
    required this.subtitle,
    this.thumbnailUrl,
    required this.shareUrl,
    this.authorName,
    this.authorAvatarUrl,
    this.onShared,
  });

  static Future<void> show({
    required BuildContext context,
    required String title,
    required String subtitle,
    String? thumbnailUrl,
    required String shareUrl,
    String? authorName,
    String? authorAvatarUrl,
    VoidCallback? onShared,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => InAppShareSheet(
        title: title,
        subtitle: subtitle,
        thumbnailUrl: thumbnailUrl,
        shareUrl: shareUrl,
        authorName: authorName,
        authorAvatarUrl: authorAvatarUrl,
        onShared: onShared,
      ),
    );
  }

  @override
  ConsumerState<InAppShareSheet> createState() => _InAppShareSheetState();
}

class _InAppShareSheetState extends ConsumerState<InAppShareSheet> {
  final Set<String> _selectedTargetIds = {};
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider).value;
    final localDb = ref.read(localDatabaseProvider);
    final localRooms = localDb.allChatRooms.toList();

    // Collect distinct chat targets
    final List<({String id, String name, String? avatar})> chatTargets = [];

    if (chatState != null && chatState.threads.isNotEmpty) {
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

    final query = _searchController.text.trim().toLowerCase();
    final filteredTargets = query.isEmpty
        ? chatTargets
        : chatTargets
            .where((t) => t.name.toLowerCase().contains(query))
            .toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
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

            // Item preview
            Row(
              children: [
                AppAvatar(
                  name: widget.authorName ?? 'Creator',
                  avatarUrl: widget.authorAvatarUrl,
                  radius: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          color: context.colors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (widget.subtitle.isNotEmpty)
                        Text(
                          widget.subtitle,
                          style: TextStyle(
                            color: context.colors.textMuted,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // In-app share targets heading
            Text(
              'Send to',
              style: TextStyle(
                color: context.colors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                color: context.colors.textPrimary,
                fontSize: 14,
              ),
              decoration: InputDecoration(
                hintText: 'Search chats',
                hintStyle: TextStyle(
                  color: context.colors.textMuted,
                  fontSize: 13.5,
                ),
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: 17,
                  color: context.colors.textMuted,
                ),
                filled: true,
                fillColor: context.colors.background,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),

            if (filteredTargets.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Text(
                  query.isEmpty ? 'No chats yet.' : 'No matching chats.',
                  style: TextStyle(
                    color: context.colors.textMuted,
                    fontSize: 13,
                  ),
                ),
              )
            else
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 82,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: filteredTargets.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 14),
                      itemBuilder: (context, idx) {
                        final target = filteredTargets[idx];
                        final isSelected =
                            _selectedTargetIds.contains(target.id);
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              if (isSelected) {
                                _selectedTargetIds.remove(target.id);
                              } else {
                                _selectedTargetIds.add(target.id);
                              }
                            });
                          },
                          child: SizedBox(
                            width: 60,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    AppAvatar(
                                      name: target.name,
                                      avatarUrl: target.avatar,
                                      radius: 24,
                                    ),
                                    if (isSelected)
                                      Positioned(
                                        right: -2,
                                        bottom: -2,
                                        child: Container(
                                          padding: const EdgeInsets.all(2.5),
                                          decoration: BoxDecoration(
                                            color: context.colors.questBlue,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: context.colors.surface,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: const Icon(
                                            LucideIcons.check,
                                            size: 10,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  target.name,
                                  style: TextStyle(
                                    color: isSelected
                                        ? context.colors.questBlue
                                        : context.colors.textPrimary,
                                    fontSize: 11,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (_selectedTargetIds.isNotEmpty) ...[
                    const SizedBox(height: 12),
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
                        onPressed: () async {
                          HapticFeedback.mediumImpact();
                          final messenger = ScaffoldMessenger.of(context);
                          final router = GoRouter.of(context);
                          final emerald = context.colors.emerald;
                          final chatNotifier = ref.read(chatProvider.notifier);
                          final targets = chatTargets
                              .where((t) => _selectedTargetIds.contains(t.id))
                              .toList();
                          final shareUrl = widget.shareUrl;
                          final thumbnailUrl = widget.thumbnailUrl;
                          final title = widget.title;
                          final subtitle = widget.subtitle;
                          final onShared = widget.onShared;
                          final authorName = widget.authorName;
                          _selectedTargetIds.clear();
                          Navigator.pop(context);

                          String targetRoute = shareUrl;
                          String? quotedItemId;
                          String quotedType = 'link';
                          String quotedMediaType = 'link';
                          String defaultSubtitle = 'Open in Quest';

                          final expMatch = RegExp(
                            r'(?:qwst\.run|questrun-one\.vercel\.app)/experience/([a-zA-Z0-9_-]+)',
                          ).firstMatch(shareUrl);
                          if (expMatch != null) {
                            quotedItemId = expMatch.group(1);
                            targetRoute = '/feed?experience=$quotedItemId';
                            quotedType = 'feed';
                            quotedMediaType = 'video';
                            defaultSubtitle = 'Watch in Quest';
                          } else if (shareUrl.contains('/ngl/')) {
                            quotedType = 'ngl';
                            defaultSubtitle = 'Send an anonymous note';
                          } else if (shareUrl.startsWith('quest://events/')) {
                            quotedType = 'event';
                            defaultSubtitle = 'View event';
                          }

                          final meta = ChatMessageMetadata(
                            quotedType: quotedType,
                            quotedItemId: quotedItemId,
                            quotedAuthorName: (authorName != null &&
                                    authorName.trim().isNotEmpty)
                                ? authorName.trim()
                                : 'Quest',
                            quotedMediaType: quotedMediaType,
                            quotedText: title,
                            microThumbnail: thumbnailUrl,
                          );

                          for (final target in targets) {
                            await chatNotifier.sendMessage(
                              threadId: target.id,
                              text: '',
                              type: MessageType.linkPreview,
                              mediaUrl: thumbnailUrl,
                              linkTitle: title,
                              linkSubtitle: subtitle.isNotEmpty
                                  ? subtitle
                                  : defaultSubtitle,
                              linkTargetRoute: targetRoute,
                              metadata: meta,
                            );
                          }
                          onShared?.call();

                          final label = targets.length == 1
                              ? 'Shared with ${targets.first.name}'
                              : 'Shared with ${targets.length} chats';
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(label),
                              backgroundColor: emerald,
                              duration: const Duration(seconds: 3),
                              action: targets.length == 1
                                  ? SnackBarAction(
                                      label: 'Open',
                                      textColor: Colors.white,
                                      onPressed: () => router.push(
                                        '/connect/${targets.first.id}',
                                      ),
                                    )
                                  : null,
                            ),
                          );
                        },
                        child: Text(
                          'Send (${_selectedTargetIds.length})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),

            const SizedBox(height: 16),
            Divider(color: context.colors.border, height: 1),
            const SizedBox(height: 16),

            // Share options
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildOption(
                  context,
                  icon: LucideIcons.link,
                  label: 'Copy Link',
                  onTap: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final emerald = context.colors.emerald;
                    final shareUrl = widget.shareUrl;
                    final onShared = widget.onShared;
                    Navigator.pop(context);
                    await Clipboard.setData(ClipboardData(text: shareUrl));
                    HapticFeedback.lightImpact();
                    onShared?.call();
                    messenger.showSnackBar(
                      SnackBar(
                        content: const Text('Link copied to clipboard'),
                        backgroundColor: emerald,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                ),
                _buildOption(
                  context,
                  icon: LucideIcons.messageCircle,
                  label: 'All Chats',
                  onTap: () {
                    final router = GoRouter.of(context);
                    final onShared = widget.onShared;
                    Navigator.pop(context);
                    HapticFeedback.lightImpact();
                    onShared?.call();
                    router.push('/connect');
                  },
                ),
                _buildOption(
                  context,
                  icon: LucideIcons.sparkles,
                  label: 'Story',
                  onTap: () {
                    final router = GoRouter.of(context);
                    final onShared = widget.onShared;
                    Navigator.pop(context);
                    HapticFeedback.lightImpact();
                    onShared?.call();
                    router.push('/create-story');
                  },
                ),
                _buildOption(
                  context,
                  icon: LucideIcons.users,
                  label: 'Guilds',
                  onTap: () {
                    final router = GoRouter.of(context);
                    final onShared = widget.onShared;
                    Navigator.pop(context);
                    HapticFeedback.lightImpact();
                    onShared?.call();
                    router.push('/communities');
                  },
                ),
                _buildOption(
                  context,
                  icon: LucideIcons.share2,
                  label: 'More',
                  onTap: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final emerald = context.colors.emerald;
                    final shareUrl = widget.shareUrl;
                    final title = widget.title;
                    final onShared = widget.onShared;
                    Navigator.pop(context);
                    HapticFeedback.lightImpact();
                    final ok = await AppShareBridge.shareOutbound(
                      text: shareUrl,
                      title: title,
                    );
                    if (ok) {
                      onShared?.call();
                    } else {
                      await Clipboard.setData(ClipboardData(text: shareUrl));
                      onShared?.call();
                      messenger.showSnackBar(
                        SnackBar(
                          content: const Text('Link copied to clipboard'),
                          backgroundColor: emerald,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOption(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.colors.questBlue.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: context.colors.questBlue, size: 22),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: context.colors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
