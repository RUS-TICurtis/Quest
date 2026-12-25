import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:video_player/video_player.dart';

/// WhatsApp-style video duration tracker, scrubbable playback bar,
/// and optional dual-handle trim timeline for [MediaEditPreviewScreen].
class VideoTrimPlaybackBar extends StatelessWidget {
  final VideoPlayerController controller;
  final Duration trimStart;
  final Duration trimEnd;
  final bool showTrimHandles;
  final ValueChanged<Duration> onTrimStartChanged;
  final ValueChanged<Duration> onTrimEndChanged;

  static const Duration minClipDuration = Duration(milliseconds: 1000);

  const VideoTrimPlaybackBar({
    super.key,
    required this.controller,
    required this.trimStart,
    required this.trimEnd,
    required this.showTrimHandles,
    required this.onTrimStartChanged,
    required this.onTrimEndChanged,
  });

  static String formatDuration(Duration d) {
    final totalSeconds = d.inSeconds.clamp(0, 35999);
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final totalMs = value.duration.inMilliseconds;
        if (totalMs <= 0) return const SizedBox.shrink();

        final startMs = trimStart.inMilliseconds.clamp(0, totalMs);
        final endMs = trimEnd.inMilliseconds.clamp(startMs, totalMs);
        final clippedDuration = Duration(
          milliseconds: (endMs - startMs).clamp(0, totalMs),
        );
        final posMs = value.position.inMilliseconds.clamp(startMs, endMs);
        final relPos = Duration(milliseconds: (posMs - startMs).clamp(0, totalMs));
        final progress = (endMs > startMs)
            ? ((posMs - startMs) / (endMs - startMs)).clamp(0.0, 1.0)
            : 0.0;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 14),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.62),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.16),
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showTrimHandles) ...[
                _TrimRangeStrip(
                  totalMs: totalMs,
                  startMs: startMs,
                  endMs: endMs,
                  posMs: posMs,
                  accentColor: colors.questBlue,
                  onStartChanged: (ms) {
                    final maxStart =
                        (endMs - minClipDuration.inMilliseconds).clamp(0, totalMs);
                    final next = Duration(milliseconds: ms.clamp(0, maxStart));
                    onTrimStartChanged(next);
                    controller.seekTo(next);
                  },
                  onEndChanged: (ms) {
                    final minEnd =
                        (startMs + minClipDuration.inMilliseconds).clamp(0, totalMs);
                    final next = Duration(milliseconds: ms.clamp(minEnd, totalMs));
                    onTrimEndChanged(next);
                  },
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      if (value.isPlaying) {
                        controller.pause();
                      } else {
                        if (posMs >= endMs - 80) {
                          controller.seekTo(Duration(milliseconds: startMs));
                        }
                        controller.play();
                      }
                    },
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        value.isPlaying ? LucideIcons.pause : LucideIcons.play,
                        color: Colors.white,
                        size: 15,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                        activeTrackColor: colors.questBlue,
                        inactiveTrackColor: Colors.white.withValues(alpha: 0.24),
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        value: progress,
                        onChanged: (v) {
                          final targetMs =
                              startMs + ((endMs - startMs) * v).round();
                          controller.seekTo(Duration(milliseconds: targetMs));
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${formatDuration(relPos)} / ${formatDuration(clippedDuration)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TrimRangeStrip extends StatelessWidget {
  final int totalMs;
  final int startMs;
  final int endMs;
  final int posMs;
  final Color accentColor;
  final ValueChanged<int> onStartChanged;
  final ValueChanged<int> onEndChanged;

  const _TrimRangeStrip({
    required this.totalMs,
    required this.startMs,
    required this.endMs,
    required this.posMs,
    required this.accentColor,
    required this.onStartChanged,
    required this.onEndChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Trim ${VideoTrimPlaybackBar.formatDuration(Duration(milliseconds: startMs))} – ${VideoTrimPlaybackBar.formatDuration(Duration(milliseconds: endMs))}',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              VideoTrimPlaybackBar.formatDuration(
                Duration(milliseconds: (endMs - startMs).clamp(0, totalMs)),
              ),
              style: TextStyle(
                color: accentColor,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.clamp(1.0, double.infinity);
            const handleWidth = 14.0;
            final usableWidth = (width - handleWidth * 2).clamp(1.0, double.infinity);

            final startFrac = (startMs / totalMs).clamp(0.0, 1.0);
            final endFrac = (endMs / totalMs).clamp(0.0, 1.0);
            final playFrac = (posMs / totalMs).clamp(0.0, 1.0);

            final leftPx = startFrac * usableWidth;
            final rightPx = endFrac * usableWidth;
            final playPx = handleWidth + playFrac * usableWidth;

            return SizedBox(
              height: 36,
              width: width,
              child: Stack(
                children: [
                  // Base timeline rail
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  // Selected trim window highlight
                  Positioned(
                    left: leftPx,
                    width: (rightPx - leftPx + handleWidth * 2)
                        .clamp(handleWidth * 2, width),
                    top: 0,
                    bottom: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: accentColor, width: 2),
                      ),
                    ),
                  ),
                  // Playhead needle
                  Positioned(
                    left: playPx.clamp(0.0, width - 2),
                    top: 2,
                    bottom: 2,
                    child: Container(
                      width: 2,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                  // Left handle
                  Positioned(
                    left: leftPx,
                    top: 0,
                    bottom: 0,
                    width: handleWidth + 10,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (details) {
                        final deltaMs =
                            (details.delta.dx / usableWidth * totalMs).round();
                        onStartChanged(startMs + deltaMs);
                      },
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: handleWidth,
                          decoration: BoxDecoration(
                            color: accentColor,
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(8),
                            ),
                          ),
                          child: const Center(
                            child: Icon(
                              LucideIcons.gripVertical,
                              size: 10,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Right handle
                  Positioned(
                    left: (rightPx + handleWidth - 10).clamp(0.0, width - handleWidth - 10),
                    top: 0,
                    bottom: 0,
                    width: handleWidth + 10,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (details) {
                        final deltaMs =
                            (details.delta.dx / usableWidth * totalMs).round();
                        onEndChanged(endMs + deltaMs);
                      },
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          width: handleWidth,
                          decoration: BoxDecoration(
                            color: accentColor,
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(8),
                            ),
                          ),
                          child: const Center(
                            child: Icon(
                              LucideIcons.gripVertical,
                              size: 10,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
