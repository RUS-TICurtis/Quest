import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class ShareMediaPreview extends StatelessWidget {
  final bool isTextMode;
  final Color textCardColor;
  final String captionText;
  final String? effectiveMediaPath;
  final bool isCurrentVideo;
  final VideoPlayerController? videoPlayerController;
  final bool isVideoPaused;
  final bool isMuted;
  final VoidCallback onTogglePlayback;
  final VoidCallback onToggleMute;
  final VoidCallback onRetake;

  const ShareMediaPreview({
    super.key,
    required this.isTextMode,
    required this.textCardColor,
    required this.captionText,
    required this.effectiveMediaPath,
    required this.isCurrentVideo,
    required this.videoPlayerController,
    required this.isVideoPaused,
    required this.isMuted,
    required this.onTogglePlayback,
    required this.onToggleMute,
    required this.onRetake,
  });

  @override
  Widget build(BuildContext context) {
    if (isTextMode) {
      return Container(
        height: 240,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: [
              textCardColor,
              textCardColor.withValues(alpha: 0.75),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: textCardColor.withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.squarePen, color: Colors.white, size: 14),
                      SizedBox(width: 4),
                      Text(
                        'TEXT EXPERIENCE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.refreshCw, color: Colors.white),
                  tooltip: 'Retake / edit text',
                  onPressed: onRetake,
                ),
              ],
            ),
            const Spacer(),
            Text(
              captionText.isNotEmpty
                  ? captionText
                  : 'Your written insight will appear here…',
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
                height: 1.35,
              ),
            ),
            const Spacer(),
          ],
        ),
      );
    }

    if (effectiveMediaPath != null && isCurrentVideo) {
      final isInitialized = videoPlayerController != null &&
          videoPlayerController!.value.isInitialized;

      return Container(
        constraints: const BoxConstraints(maxHeight: 340),
        width: double.infinity,
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isInitialized)
              GestureDetector(
                onTap: onTogglePlayback,
                child: AspectRatio(
                  aspectRatio: videoPlayerController!.value.aspectRatio,
                  child: VideoPlayer(videoPlayerController!),
                ),
              )
            else
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),

            // Play / Pause central indicator
            if (isInitialized && isVideoPaused)
              GestureDetector(
                onTap: onTogglePlayback,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.play,
                    size: 40,
                    color: Colors.white,
                  ),
                ),
              ),

            // Top Retake action button
            Positioned(
              top: 12,
              left: 12,
              child: GestureDetector(
                onTap: onRetake,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                      width: 1,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.rotateCcw, color: Colors.white, size: 14),
                      SizedBox(width: 4),
                      Text(
                        'Retake',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Bottom Audio Mute toggle
            if (isInitialized)
              Positioned(
                bottom: 12,
                right: 12,
                child: GestureDetector(
                  onTap: onToggleMute,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isMuted ? LucideIcons.volumeX : LucideIcons.volume2,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // Photo Preview
    return Container(
      constraints: const BoxConstraints(maxHeight: 340),
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (effectiveMediaPath != null)
            kIsWeb
                ? Image.network(
                    effectiveMediaPath!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.imageOff,
                                size: 48, color: context.colors.textMuted),
                            const SizedBox(height: 8),
                            Text('Photo Preview',
                                style: TextStyle(color: context.colors.textMuted)),
                          ],
                        ),
                      );
                    },
                  )
                : Image.file(
                    File(effectiveMediaPath!),
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.imageOff,
                                size: 48, color: context.colors.textMuted),
                            const SizedBox(height: 8),
                            Text('Photo Preview',
                                style: TextStyle(color: context.colors.textMuted)),
                          ],
                        ),
                      );
                    },
                  )
          else
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.image, size: 48, color: context.colors.textMuted),
                  const SizedBox(height: 8),
                  Text('Media Preview',
                      style: TextStyle(color: context.colors.textMuted)),
                ],
              ),
            ),

          // Retake button on photo
          Positioned(
            top: 12,
            left: 12,
            child: GestureDetector(
              onTap: onRetake,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.rotateCcw, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'Retake',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
