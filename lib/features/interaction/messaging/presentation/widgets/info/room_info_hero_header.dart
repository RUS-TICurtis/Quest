import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Collapsible Telegram-style full-bleed hero avatar header for `RoomInfoScreen`.
/// Smoothly morphs from a 300dp hero image with dark bottom scrim into a
/// pinned 56dp flat tonal AppBar with a 40dp circular avatar and title.
class RoomInfoHeroHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? avatarUrl;
  final bool isAdmin;
  final bool isChannel;
  final bool isUpdatingPhoto;
  final VoidCallback onBack;
  final VoidCallback onShowLinkModal;
  final VoidCallback onSearch;
  final VoidCallback onLeave;
  final VoidCallback? onSetPhoto;

  const RoomInfoHeroHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.avatarUrl,
    required this.isAdmin,
    required this.isChannel,
    this.isUpdatingPhoto = false,
    required this.onBack,
    required this.onShowLinkModal,
    required this.onSearch,
    required this.onLeave,
    this.onSetPhoto,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const double expandedHeight = 300;
    final topPadding = MediaQuery.paddingOf(context).top;

    return SliverAppBar(
      expandedHeight: expandedHeight,
      pinned: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: colors.surface,
      automaticallyImplyLeading: false,
      leading: IconButton(
        icon: Icon(LucideIcons.arrowLeft, color: Colors.white),
        onPressed: () {
          HapticFeedback.lightImpact();
          onBack();
        },
      ),
      actions: [
        IconButton(
          tooltip: 'Share link',
          icon: const Icon(LucideIcons.qrCode, color: Colors.white, size: 20),
          onPressed: () {
            HapticFeedback.lightImpact();
            onShowLinkModal();
          },
        ),
        PopupMenuButton<String>(
          icon: const Icon(LucideIcons.ellipsisVertical, color: Colors.white),
          color: colors.surface,
          onSelected: (value) {
            if (value == 'search') onSearch();
            if (value == 'share') onShowLinkModal();
            if (value == 'leave') onLeave();
          },
          itemBuilder: (ctx) => [
            PopupMenuItem(
              value: 'search',
              child: Text('Search in chat',
                  style: TextStyle(color: colors.textPrimary)),
            ),
            PopupMenuItem(
              value: 'share',
              child: Text('Copy / Share link',
                  style: TextStyle(color: colors.textPrimary)),
            ),
            PopupMenuItem(
              value: 'leave',
              child: Text(
                isChannel ? 'Leave Channel' : 'Leave Group',
                style: TextStyle(color: colors.crimson),
              ),
            ),
          ],
        ),
      ],
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final maxExtent = expandedHeight + topPadding;
          final minExtent = kToolbarHeight + topPadding;
          final t = ((maxExtent - constraints.maxHeight) /
                  (maxExtent - minExtent))
              .clamp(0.0, 1.0);
          final hasImage = avatarUrl != null && avatarUrl!.trim().isNotEmpty;

          return Stack(
            fit: StackFit.expand,
            children: [
              // Expanded full-bleed hero image (fades out as it collapses)
              Opacity(
                opacity: (1.0 - t * 1.4).clamp(0.0, 1.0),
                child: hasImage
                    ? CachedNetworkImage(
                        memCacheWidth: 320,
                        imageUrl: avatarUrl!,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => _fallbackHero(colors),
                      )
                    : _fallbackHero(colors),
              ),
              // Subtle dark top + bottom scrims for legible white controls & text
              IgnorePointer(
                child: Opacity(
                  opacity: (1.0 - t * 1.2).clamp(0.0, 1.0),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black38,
                          Colors.transparent,
                          Colors.transparent,
                          Colors.black54,
                        ],
                        stops: [0.0, 0.25, 0.58, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              // Collapsed solid tonal AppBar overlay
              if (t > 0.65)
                Positioned.fill(
                  child: Opacity(
                    opacity: ((t - 0.65) / 0.35).clamp(0.0, 1.0),
                    child: Container(
                      color: colors.surface,
                      padding: EdgeInsets.only(
                        top: topPadding,
                        left: 52,
                        right: 96,
                      ),
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          AppAvatar(
                            name: title,
                            avatarUrl: avatarUrl,
                            radius: 19,
                            fontSize: 15,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // Expanded bottom-left identity overlay
              if (t < 0.7)
                Positioned(
                  left: 16,
                  right: isAdmin ? 84 : 16,
                  bottom: 14,
                  child: Opacity(
                    opacity: (1.0 - t * 1.6).clamp(0.0, 1.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              // Overlapping Set Photo button for admins/creators
              if (isAdmin && onSetPhoto != null && t < 0.45)
                Positioned(
                  right: 16,
                  bottom: 14,
                  child: Opacity(
                    opacity: (1.0 - t * 2.2).clamp(0.0, 1.0),
                    child: Material(
                      color: colors.questBlue,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: isUpdatingPhoto ? null : onSetPhoto,
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: Center(
                            child: isUpdatingPhoto
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    LucideIcons.camera,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _fallbackHero(AppColorsExtension colors) {
    final initial = title.trim().isNotEmpty ? title.trim()[0].toUpperCase() : '?';
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.questBlue.withValues(alpha: 0.78),
            colors.auroraPurple.withValues(alpha: 0.65),
          ],
        ),
      ),
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 88,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
