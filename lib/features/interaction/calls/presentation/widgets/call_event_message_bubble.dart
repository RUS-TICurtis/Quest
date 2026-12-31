import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// WhatsApp / Telegram-style inline call event bubble rendered inside DM threads.
class CallEventMessageBubble extends StatelessWidget {
  final String summaryText;
  final bool isVideo;
  final bool isMissed;
  final bool isDeclined;
  final bool isOutgoing;
  final String time;
  final VoidCallback? onCallBack;

  const CallEventMessageBubble({
    super.key,
    required this.summaryText,
    required this.isVideo,
    required this.isMissed,
    required this.isDeclined,
    required this.isOutgoing,
    required this.time,
    this.onCallBack,
  });

  static const IconData _videoIcon = LucideIcons.video;
  static const IconData _phoneIcon = LucideIcons.phone;
  static const IconData _missedIcon = LucideIcons.phoneMissed;
  static const IconData _incomingIcon = LucideIcons.phoneIncoming;
  static const IconData _outgoingIcon = LucideIcons.phoneOutgoing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = (isMissed || isDeclined) ? AppColors.crimson : AppColors.emerald;
    final leadingIcon = isMissed
        ? _missedIcon
        : isVideo
            ? _videoIcon
            : (isOutgoing ? _outgoingIcon : _incomingIcon);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onCallBack == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onCallBack!();
              },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minWidth: 196, maxWidth: 268),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.84),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.textPrimary.withValues(alpha: 0.10),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(leadingIcon, size: 18, color: accent),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      summaryText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            isMissed
                                ? 'Tap to call back'
                                : (isOutgoing ? 'Outgoing' : 'Incoming'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isMissed ? accent : colors.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          time,
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 11,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onCallBack != null) ...[
                const SizedBox(width: 8),
                Icon(
                  isVideo ? _videoIcon : _phoneIcon,
                  size: 16,
                  color: colors.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
