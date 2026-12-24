import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:quest/core/widgets/local_image_helper.dart';

/// Reusable application-wide avatar component with persistent disk caching
/// via [CachedNetworkImage] and an initial-letter fallback.
class AppAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String? name;
  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double? fontSize;
  final bool isOnline;
  final bool showOnlineBadge;
  final VoidCallback? onTap;
  final Border? border;

  const AppAvatar({
    super.key,
    this.avatarUrl,
    this.name,
    this.radius = 20,
    this.backgroundColor,
    this.foregroundColor,
    this.fontSize,
    this.isOnline = false,
    this.showOnlineBadge = false,
    this.onTap,
    this.border,
  });

  /// Returns true when [url] points to a local file path rather than HTTP(S).
  static bool isLocalFile(String url) {
    final trimmed = url.trim();
    return trimmed.isNotEmpty &&
        !trimmed.startsWith('http://') &&
        !trimmed.startsWith('https://');
  }

  /// Returns a disk-cached [ImageProvider] for avatar URLs (or local file
  /// provider for offline-first pending avatars), bounded to [maxSize].
  static ImageProvider cachedImageProvider(String url, {int maxSize = 256}) {
    final trimmed = url.trim();
    if (isLocalFile(trimmed)) {
      final local = createLocalImageProvider(trimmed);
      if (local != null) return local;
    }
    return CachedNetworkImageProvider(
      trimmed,
      maxWidth: maxSize,
      maxHeight: maxSize,
    );
  }

  /// Evicts an avatar URL or local file path from both persistent disk cache
  /// and Flutter's in-memory [ImageCache].
  static Future<void> evictAvatarCache(String? url) async {
    final trimmed = url?.trim() ?? '';
    if (trimmed.isEmpty) return;
    try {
      if (isLocalFile(trimmed)) {
        await evictLocalImageProvider(trimmed);
        return;
      }
      await CachedNetworkImage.evictFromCache(trimmed);
      await CachedNetworkImageProvider(
        trimmed,
        maxWidth: 256,
        maxHeight: 256,
      ).evict();
      await CachedNetworkImageProvider(
        trimmed,
        maxWidth: 1024,
        maxHeight: 1024,
      ).evict();
      await CachedNetworkImageProvider(trimmed).evict();
    } catch (_) {}
  }

  /// Extracts the first character of the display name (uppercased).
  /// Falls back to 'U' (for User) if no valid name is available.
  static String getInitial(String? name) {
    if (name == null || name.trim().isEmpty) return 'U';
    final trimmed = name.trim();
    return trimmed.characters.first.toUpperCase();
  }

  /// Generates a consistent, aesthetically pleasant accent color for a user.
  static Color getAccentColor(String? name) {
    const palette = [
      Color(0xFF2563EB), // Quest Blue
      Color(0xFF7C3AED), // Violet
      Color(0xFF059669), // Emerald
      Color(0xFFD97706), // Amber
      Color(0xFFE11D48), // Rose
      Color(0xFF0891B2), // Cyan
      Color(0xFF4F46E5), // Indigo
      Color(0xFF0D9488), // Teal
      Color(0xFFDB2777), // Pink
    ];
    if (name == null || name.trim().isEmpty) return palette[0];
    final hash = name.trim().codeUnits.fold<int>(0, (prev, elem) => prev + elem);
    return palette[hash % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final trimmedAvatar = avatarUrl?.trim() ?? '';
    final isCortex = trimmedAvatar == 'asset:cortex_mascot' ||
        (trimmedAvatar.isEmpty &&
            (name == 'Cortex - AI Guide' ||
                name == 'Cortex AI Guide' ||
                name == 'Cortex'));
    if (isCortex) {
      return ClipOval(
        child: Container(
          width: radius * 2,
          height: radius * 2,
          decoration: BoxDecoration(
            color: backgroundColor ?? const Color(0xFF0F131A),
            shape: BoxShape.circle,
            border: border,
          ),
          padding: EdgeInsets.all(radius * 0.22),
          child: Image.asset(
            'assets/images/cortex_mascot.png',
            fit: BoxFit.contain,
          ),
        ),
      );
    }

    final initial = getInitial(name);
    final accentColor = getAccentColor(name);
    final bg = backgroundColor ?? accentColor.withValues(alpha: 0.2);
    final fg = foregroundColor ?? accentColor;
    final effectiveFontSize = fontSize ?? (radius * 0.85);

    final hasNetworkImage = avatarUrl != null && avatarUrl!.trim().isNotEmpty;
    const cachePx = 256;

    Widget fallbackWidget() => Container(
          width: radius * 2,
          height: radius * 2,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: border,
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: TextStyle(
              color: fg,
              fontSize: effectiveFontSize,
              fontWeight: FontWeight.bold,
              height: 1,
            ),
          ),
        );

    Widget avatarWidget = hasNetworkImage
        ? Container(
            width: radius * 2,
            height: radius * 2,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: border,
            ),
            child: ClipOval(
              child: isLocalFile(avatarUrl!)
                  ? (buildLocalImageWidget(
                          avatarUrl!,
                          key: ValueKey(avatarUrl!.trim()),
                          width: radius * 2,
                          height: radius * 2,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => fallbackWidget(),
                        ) ??
                        fallbackWidget())
                  : CachedNetworkImage(
                      key: ValueKey(avatarUrl!.trim()),
                      imageUrl: avatarUrl!.trim(),
                      width: radius * 2,
                      height: radius * 2,
                      fit: BoxFit.cover,
                      memCacheWidth: cachePx,
                      memCacheHeight: cachePx,
                      fadeInDuration: Duration.zero,
                      fadeOutDuration: Duration.zero,
                      placeholder: (_, _) => fallbackWidget(),
                      errorWidget: (_, _, _) => fallbackWidget(),
                    ),
            ),
          )
        : fallbackWidget();

    if (showOnlineBadge) {
      avatarWidget = Stack(
        clipBehavior: Clip.none,
        children: [
          avatarWidget,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: (radius * 0.55).clamp(8.0, 14.0),
              height: (radius * 0.55).clamp(8.0, 14.0),
              decoration: BoxDecoration(
                color: isOnline ? const Color(0xFF10B981) : Colors.grey,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  width: 2,
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: avatarWidget,
      );
    }

    return avatarWidget;
  }
}
