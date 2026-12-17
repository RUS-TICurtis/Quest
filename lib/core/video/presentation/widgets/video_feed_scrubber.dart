import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

/// Minimal TikTok/Reels-style bottom seek scrubber for [VideoFeed].
/// Hairline 2.5px bar at rest; expands to 6px with tabular `mm:ss / mm:ss`
/// readout while scrubbing.
class VideoFeedScrubber extends StatefulWidget {
  final VideoPlayerController controller;

  const VideoFeedScrubber({super.key, required this.controller});

  @override
  State<VideoFeedScrubber> createState() => _VideoFeedScrubberState();
}

class _VideoFeedScrubberState extends State<VideoFeedScrubber> {
  bool _isDragging = false;
  double _dragProgress = 0.0;

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString();
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        final duration = value.duration;
        if (!value.isInitialized || duration.inMilliseconds <= 0) {
          return const SizedBox.shrink();
        }
        final position = value.position;
        final progress = _isDragging
            ? _dragProgress
            : (position.inMilliseconds / duration.inMilliseconds)
                .clamp(0.0, 1.0);
        final displayPos = _isDragging
            ? Duration(
                milliseconds: (_dragProgress * duration.inMilliseconds).round(),
              )
            : position;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isDragging)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${_fmt(displayPos)} / ${_fmt(duration)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            SliderTheme(
              data: SliderThemeData(
                trackHeight: _isDragging ? 5.5 : 2.5,
                thumbShape: RoundSliderThumbShape(
                  enabledThumbRadius: _isDragging ? 6.5 : 0.0,
                ),
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 14),
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.25),
                thumbColor: Colors.white,
              ),
              child: Slider(
                value: progress,
                onChangeStart: (v) {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _isDragging = true;
                    _dragProgress = v;
                  });
                },
                onChanged: (v) => setState(() => _dragProgress = v),
                onChangeEnd: (v) {
                  final targetMs = (v * duration.inMilliseconds).round();
                  widget.controller.seekTo(Duration(milliseconds: targetMs));
                  setState(() => _isDragging = false);
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
