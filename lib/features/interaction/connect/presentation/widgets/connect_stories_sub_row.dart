import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/collapsible_stories_header.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_connection_status.dart';

/// WhatsApp-style slim sub-row shown directly underneath the Connect top bar
/// on the `Chats` tab: displays overlapping tiny Stories avatars on the left
/// (tap or drag down to expand) and a subtle syncing indicator on the right
/// when actively updating.
class ConnectStoriesSubRow extends StatelessWidget {
  final bool visible;
  final ConnectSyncStatus syncStatus;
  final VoidCallback onExpandStories;

  const ConnectStoriesSubRow({
    super.key,
    required this.visible,
    required this.syncStatus,
    required this.onExpandStories,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final showSyncing =
        syncStatus == ConnectSyncStatus.connecting ||
        syncStatus == ConnectSyncStatus.updating;

    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: visible
          ? Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Row(
                children: [
                  CollapsedStoriesMiniStack(
                    onTapToggle: onExpandStories,
                  ),
                  const Spacer(),
                  if (showSyncing)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: colors.questBlue,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          syncStatus == ConnectSyncStatus.connecting
                              ? 'Syncing…'
                              : 'Updating…',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
