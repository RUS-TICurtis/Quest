import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/satin_modal_dialog.dart';

class CallTypeSheet extends StatelessWidget {
  final String peerName;
  final ValueChanged<CallType> onSelect;

  const CallTypeSheet({
    super.key,
    required this.peerName,
    required this.onSelect,
  });

  static Future<void> show(
    BuildContext context, {
    required String peerName,
    required ValueChanged<CallType> onSelect,
  }) {
    return showSatinModalDialog<void>(
      context: context,
      maxWidth: 340,
      barrierLabel: 'Dismiss call options',
      builder: (_) => CallTypeSheet(
        peerName: peerName,
        onSelect: onSelect,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Call $peerName',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: colors.questBlue.withValues(alpha: 0.15),
                child: Icon(LucideIcons.phone, color: colors.questBlue, size: 20),
              ),
              title: Text(
                'Voice Call',
                style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Crystal-clear voice',
                style: TextStyle(color: colors.textSecondary, fontSize: 12),
              ),
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
                onSelect(CallType.audio);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: colors.emerald.withValues(alpha: 0.15),
                child: Icon(LucideIcons.video, color: colors.emerald, size: 20),
              ),
              title: Text(
                'Video Call',
                style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '1:1 live camera & audio',
                style: TextStyle(color: colors.textSecondary, fontSize: 12),
              ),
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
                onSelect(CallType.video);
              },
            ),
        ],
      ),
    );
  }
}
