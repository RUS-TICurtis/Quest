import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Displays archived conversations with tap-to-open and one-tap/long-press unarchive.
class ArchivedChatsScreen extends ConsumerWidget {
  const ArchivedChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final threads = ref.watch(chatProvider).value?.threads ?? const [];
    final archived = threads.where((t) => t.isArchived).toList();

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        title: Text(
          'Archived Chats',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: () {
            HapticFeedback.lightImpact();
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/connect');
            }
          },
        ),
      ),
      body: archived.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.archiveRestore,
                      size: 40,
                      color: colors.textMuted,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No Archived Chats',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Long-press any conversation in Connect to archive it.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.textMuted, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              itemCount: archived.length,
              separatorBuilder: (_, _) => Divider(
                color: colors.border,
                height: 1,
                indent: 74,
              ),
              itemBuilder: (context, index) {
                final thread = archived[index];
                final hasDraft = thread.draftText != null &&
                    thread.draftText!.trim().isNotEmpty;

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  leading: AppAvatar(
                    name: thread.name,
                    avatarUrl: thread.avatarUrl,
                    radius: 24,
                  ),
                  title: Text(
                    thread.name,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: hasDraft
                      ? RichText(
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            children: [
                              TextSpan(
                                text: 'Draft: ',
                                style: TextStyle(
                                  color: colors.crimson,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              TextSpan(
                                text: thread.draftText!.trim(),
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Text(
                          thread.lastMessage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                  trailing: IconButton(
                    tooltip: 'Unarchive',
                    icon: Icon(
                      LucideIcons.archiveRestore,
                      color: colors.questBlue,
                      size: 20,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      ref
                          .read(chatProvider.notifier)
                          .toggleArchiveThread(thread.id);
                    },
                  ),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    context.push('/connect/${thread.id}');
                  },
                );
              },
            ),
    );
  }
}
