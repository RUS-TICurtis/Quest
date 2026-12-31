import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/satin_modal_dialog.dart';

enum MuteChoice {
  unmute,
  oneHour,
  eightHours,
  oneWeek,
  always,
}

extension MuteChoiceExtension on MuteChoice {
  String get label {
    switch (this) {
      case MuteChoice.unmute:
        return 'Unmute notifications';
      case MuteChoice.oneHour:
        return '1 hour';
      case MuteChoice.eightHours:
        return '8 hours';
      case MuteChoice.oneWeek:
        return '1 week';
      case MuteChoice.always:
        return 'Always';
    }
  }

  /// Returns epoch ms when a timed mute expires, or `null` for permanent/unmute.
  int? expiresAtEpochMs() {
    final now = DateTime.now();
    switch (this) {
      case MuteChoice.oneHour:
        return now.add(const Duration(hours: 1)).millisecondsSinceEpoch;
      case MuteChoice.eightHours:
        return now.add(const Duration(hours: 8)).millisecondsSinceEpoch;
      case MuteChoice.oneWeek:
        return now.add(const Duration(days: 7)).millisecondsSinceEpoch;
      case MuteChoice.always:
      case MuteChoice.unmute:
        return null;
    }
  }
}

/// Telegram/WhatsApp-style blurred floating modal for choosing mute duration.
class MuteDurationModal extends StatelessWidget {
  final String title;
  final bool isCurrentlyMuted;

  const MuteDurationModal({
    super.key,
    required this.title,
    required this.isCurrentlyMuted,
  });

  static Future<MuteChoice?> show(
    BuildContext context, {
    required String title,
    required bool isCurrentlyMuted,
  }) {
    return showSatinModalDialog<MuteChoice>(
      context: context,
      maxWidth: 320,
      barrierLabel: 'Dismiss mute options',
      builder: (_) => MuteDurationModal(
        title: title,
        isCurrentlyMuted: isCurrentlyMuted,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Row(
            children: [
              Icon(
                isCurrentlyMuted ? LucideIcons.bell : LucideIcons.bellOff,
                color: colors.questBlue,
                size: 19,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        Divider(
          height: 0.5,
          thickness: 0.5,
          color: colors.border.withValues(alpha: 0.6),
        ),
        if (isCurrentlyMuted)
          _MuteOptionRow(
            icon: LucideIcons.bell,
            label: MuteChoice.unmute.label,
            accentColor: colors.questBlue,
            onTap: () => Navigator.of(context).pop(MuteChoice.unmute),
          ),
        _MuteOptionRow(
          icon: LucideIcons.clock,
          label: MuteChoice.oneHour.label,
          onTap: () => Navigator.of(context).pop(MuteChoice.oneHour),
        ),
        _MuteOptionRow(
          icon: LucideIcons.moon,
          label: MuteChoice.eightHours.label,
          onTap: () => Navigator.of(context).pop(MuteChoice.eightHours),
        ),
        _MuteOptionRow(
          icon: LucideIcons.calendarDays,
          label: MuteChoice.oneWeek.label,
          onTap: () => Navigator.of(context).pop(MuteChoice.oneWeek),
        ),
        _MuteOptionRow(
          icon: LucideIcons.volumeX,
          label: MuteChoice.always.label,
          showDivider: false,
          onTap: () => Navigator.of(context).pop(MuteChoice.always),
        ),
      ],
    );
  }
}

class _MuteOptionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? accentColor;
  final bool showDivider;

  const _MuteOptionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accentColor,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = accentColor ?? colors.textPrimary;

    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          border: showDivider
              ? Border(
                  bottom: BorderSide(
                    color: colors.border.withValues(alpha: 0.4),
                    width: 0.5,
                  ),
                )
              : null,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
