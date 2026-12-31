import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Anti-card edge-to-edge call history row modeled after WhatsApp/Telegram Calls.
class CallHistoryTile extends StatefulWidget {
  final CallLog log;
  final VoidCallback onVoiceCall;
  final VoidCallback onVideoCall;
  final VoidCallback onDelete;

  const CallHistoryTile({
    super.key,
    required this.log,
    required this.onVoiceCall,
    required this.onVideoCall,
    required this.onDelete,
  });

  static const IconData _phoneIcon = LucideIcons.phone;
  static const IconData _videoIcon = LucideIcons.video;
  static const IconData _missedIcon = LucideIcons.phoneMissed;
  static const IconData _incomingIcon = LucideIcons.phoneIncoming;
  static const IconData _outgoingIcon = LucideIcons.phoneOutgoing;
  static const IconData _trashIcon = LucideIcons.trash2;

  @override
  State<CallHistoryTile> createState() => _CallHistoryTileState();
}

class _CallHistoryTileState extends State<CallHistoryTile> {
  bool _hovered = false;

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final isToday = local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    if (isToday) return '$hh:$mm';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[local.month - 1]} ${local.day}, $hh:$mm';
  }

  String _formatSubtitle() {
    final log = widget.log;
    final isOut = log.direction == 'outgoing';
    final prefix = switch (log.status) {
      'missed' => isOut ? 'Unanswered' : 'Missed',
      'declined' => 'Declined',
      'busy' => 'Busy',
      _ => isOut ? 'Outgoing' : 'Incoming',
    };
    if (log.durationSeconds > 0) {
      final mins = log.durationSeconds ~/ 60;
      final secs = log.durationSeconds % 60;
      final dur = mins > 0 ? '${mins}m ${secs}s' : '${secs}s';
      return '$prefix · $dur · ${_formatTimestamp(log.createdAt)}';
    }
    return '$prefix · ${_formatTimestamp(log.createdAt)}';
  }

  Future<void> _showContextMenu(BuildContext context, Offset globalPos) async {
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPos.dx,
        globalPos.dy,
        globalPos.dx,
        globalPos.dy,
      ),
      items: const [
        PopupMenuItem(value: 'voice', child: Text('Voice call')),
        PopupMenuItem(value: 'video', child: Text('Video call')),
        PopupMenuItem(value: 'delete', child: Text('Delete entry')),
      ],
    );
    switch (selected) {
      case 'voice':
        widget.onVoiceCall();
      case 'video':
        widget.onVideoCall();
      case 'delete':
        widget.onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final log = widget.log;
    final isMissed = log.status == 'missed';
    final isOutgoing = log.direction == 'outgoing';
    final hasAvatar =
        log.peerAvatarUrl != null && log.peerAvatarUrl!.trim().isNotEmpty;
    final initial =
        log.peerName.trim().isNotEmpty ? log.peerName.trim()[0].toUpperCase() : 'Q';
    final dirIcon = isMissed
        ? CallHistoryTile._missedIcon
        : (isOutgoing
            ? CallHistoryTile._outgoingIcon
            : CallHistoryTile._incomingIcon);
    final dirColor = isMissed ? AppColors.crimson : AppColors.emerald;

    return Dismissible(
      key: ValueKey('call_log_${log.callId}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => widget.onDelete(),
      background: Container(
        color: AppColors.crimson,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(
          CallHistoryTile._trashIcon,
          color: Colors.white,
          size: 20,
        ),
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            if (log.callType == 'video') {
              widget.onVideoCall();
            } else {
              widget.onVoiceCall();
            }
          },
          onSecondaryTapDown: (d) => _showContextMenu(context, d.globalPosition),
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            color: _hovered
                ? colors.textPrimary.withValues(alpha: 0.05)
                : Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: colors.surface,
                  backgroundImage:
                      hasAvatar ? NetworkImage(log.peerAvatarUrl!) : null,
                  child: !hasAvatar
                      ? Text(
                          initial,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        log.peerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isMissed
                              ? AppColors.crimson
                              : colors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(dirIcon, size: 13, color: dirColor),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              _formatSubtitle(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 12.5,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    widget.onVoiceCall();
                  },
                  icon: Icon(
                    CallHistoryTile._phoneIcon,
                    size: 19,
                    color: colors.textSecondary,
                  ),
                  tooltip: 'Voice call',
                ),
                IconButton(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    widget.onVideoCall();
                  },
                  icon: Icon(
                    CallHistoryTile._videoIcon,
                    size: 19,
                    color: colors.textSecondary,
                  ),
                  tooltip: 'Video call',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
