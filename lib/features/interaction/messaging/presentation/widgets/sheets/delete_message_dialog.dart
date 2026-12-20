import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

enum DeleteMessageChoice {
  cancel,
  deleteForMe,
  deleteForEveryone,
}

/// Confirmation dialog for deleting one or more chat messages.
///
/// Offers "Delete for everyone" only when all targeted messages were sent by
/// the current user; otherwise offers only "Delete for me".
class DeleteMessageDialog extends StatelessWidget {
  final int count;
  final bool canDeleteForEveryone;
  final String? peerName;

  const DeleteMessageDialog({
    super.key,
    this.count = 1,
    required this.canDeleteForEveryone,
    this.peerName,
  });

  static Future<DeleteMessageChoice> show(
    BuildContext context, {
    int count = 1,
    required bool canDeleteForEveryone,
    String? peerName,
  }) async {
    HapticFeedback.selectionClick();
    final result = await showDialog<DeleteMessageChoice>(
      context: context,
      builder: (_) => DeleteMessageDialog(
        count: count,
        canDeleteForEveryone: canDeleteForEveryone,
        peerName: peerName,
      ),
    );
    return result ?? DeleteMessageChoice.cancel;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final title = count > 1 ? 'Delete $count messages?' : 'Delete message?';
    final otherLabel =
        (peerName != null && peerName!.trim().isNotEmpty) ? peerName! : 'the other person';

    final body = canDeleteForEveryone
        ? (count > 1
            ? 'You can delete these messages just for yourself, or remove them for everyone in this chat.'
            : 'You can delete this message just for yourself, or remove it for everyone in this chat.')
        : (count > 1
            ? 'These messages will be removed for you only. Messages sent by $otherLabel will still remain visible to them.'
            : 'This message will be removed for you only and will still remain visible to $otherLabel.');

    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.border),
      ),
      title: Row(
        children: [
          Icon(LucideIcons.trash2, color: colors.crimson, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        body,
        style: TextStyle(
          color: colors.textSecondary,
          fontSize: 13.5,
          height: 1.4,
        ),
      ),
      actionsAlignment: MainAxisAlignment.end,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(DeleteMessageChoice.cancel),
          child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
        ),
        if (canDeleteForEveryone) ...[
          TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).pop(DeleteMessageChoice.deleteForMe);
            },
            child: Text(
              'Delete for me',
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.crimson,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              HapticFeedback.heavyImpact();
              Navigator.of(context).pop(DeleteMessageChoice.deleteForEveryone);
            },
            child: const Text(
              'Delete for everyone',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ] else
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.crimson,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              HapticFeedback.mediumImpact();
              Navigator.of(context).pop(DeleteMessageChoice.deleteForMe);
            },
            child: const Text(
              'Delete for me',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}
