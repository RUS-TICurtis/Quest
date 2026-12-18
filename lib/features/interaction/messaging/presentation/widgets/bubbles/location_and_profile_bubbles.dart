import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Compact dark location pin card bubble for shared GPS locations in chat.
class LocationPinBubble extends StatelessWidget {
  final double latitude;
  final double longitude;
  final String label;
  final bool isMe;
  final String time;
  final VoidCallback? onTap;

  const LocationPinBubble({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.label,
    required this.isMe,
    required this.time,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap?.call();
        },
        child: Container(
          width: 248,
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: isMe ? colors.questBlue.withValues(alpha: 0.22) : colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isMe
                  ? colors.questBlue.withValues(alpha: 0.45)
                  : colors.border,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Stylized dark radar-grid map header
              Container(
                height: 100,
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                  ),
                ),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.emerald.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.emerald, width: 1.5),
                    ),
                    child: const Icon(
                      LucideIcons.mapPin,
                      color: AppColors.emerald,
                      size: 22,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          '${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const Spacer(),
                        Text(
                          time,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact Quest Explorer profile card bubble shared inside chat.
class ProfileCardBubble extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final bool isMe;
  final String time;
  final VoidCallback? onTap;

  const ProfileCardBubble({
    super.key,
    required this.name,
    this.avatarUrl,
    required this.isMe,
    required this.time,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap?.call();
        },
        child: Container(
          width: 240,
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isMe ? colors.questBlue.withValues(alpha: 0.2) : colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isMe
                  ? colors.questBlue.withValues(alpha: 0.45)
                  : colors.border,
            ),
          ),
          child: Row(
            children: [
              AppAvatar(name: name, avatarUrl: avatarUrl, radius: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Quest Explorer • $time',
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: colors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sealed WhatsApp-style `① Photo` / `① Video` View Once pill that opens media
/// once and locks itself as `Opened` afterward.
class ViewOnceMediaPill extends StatefulWidget {
  final bool isVideo;
  final bool isMe;
  final String time;
  final VoidCallback onOpenOnce;

  const ViewOnceMediaPill({
    super.key,
    required this.isVideo,
    required this.isMe,
    required this.time,
    required this.onOpenOnce,
  });

  @override
  State<ViewOnceMediaPill> createState() => _ViewOnceMediaPillState();
}

class _ViewOnceMediaPillState extends State<ViewOnceMediaPill> {
  bool _opened = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Align(
      alignment: widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: _opened
            ? null
            : () {
                HapticFeedback.lightImpact();
                setState(() => _opened = true);
                widget.onOpenOnce();
              },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: widget.isMe
                ? colors.questBlue.withValues(alpha: _opened ? 0.1 : 0.24)
                : colors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _opened
                  ? colors.border.withValues(alpha: 0.4)
                  : colors.questBlue.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _opened ? LucideIcons.circleCheck : LucideIcons.circleDot,
                size: 17,
                color: _opened ? colors.textMuted : colors.questBlue,
              ),
              const SizedBox(width: 8),
              Text(
                _opened
                    ? 'Opened'
                    : (widget.isVideo ? 'Video (View Once)' : 'Photo (View Once)'),
                style: TextStyle(
                  color: _opened ? colors.textMuted : colors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  fontStyle: _opened ? FontStyle.italic : FontStyle.normal,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                widget.time,
                style: TextStyle(color: colors.textMuted, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
