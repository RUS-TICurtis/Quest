import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Displays an animated GIF or WebP sticker for [autoFreezeDuration] (default
/// 6 seconds), then pauses its ticker to freeze on the current frame and save
/// RAM/CPU. Tapping while frozen replays for another cycle; tapping while
/// playing invokes [onTapWhilePlaying] (e.g., open fullscreen).
class PausableAnimatedMedia extends StatefulWidget {
  final String imageUrl;
  final BoxFit fit;
  final Duration autoFreezeDuration;
  final Widget Function(BuildContext, String)? placeholder;
  final Widget Function(BuildContext, String, Object)? errorWidget;
  final VoidCallback? onTapWhilePlaying;
  final bool showPausedBadge;

  const PausableAnimatedMedia({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.contain,
    this.autoFreezeDuration = const Duration(seconds: 6),
    this.placeholder,
    this.errorWidget,
    this.onTapWhilePlaying,
    this.showPausedBadge = true,
  });

  @override
  State<PausableAnimatedMedia> createState() => _PausableAnimatedMediaState();
}

class _PausableAnimatedMediaState extends State<PausableAnimatedMedia> {
  bool _isPlaying = true;
  Timer? _freezeTimer;

  @override
  void initState() {
    super.initState();
    _armFreezeTimer();
  }

  @override
  void didUpdateWidget(covariant PausableAnimatedMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _isPlaying = true;
      _armFreezeTimer();
    }
  }

  void _armFreezeTimer() {
    _freezeTimer?.cancel();
    _freezeTimer = Timer(widget.autoFreezeDuration, () {
      if (mounted && _isPlaying) {
        setState(() => _isPlaying = false);
      }
    });
  }

  void _handleTap() {
    if (!_isPlaying) {
      HapticFeedback.selectionClick();
      setState(() => _isPlaying = true);
      _armFreezeTimer();
    } else {
      widget.onTapWhilePlaying?.call();
    }
  }

  @override
  void dispose() {
    _freezeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _handleTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TickerMode(
            enabled: _isPlaying,
            child: CachedNetworkImage(
              memCacheWidth: 360,
              imageUrl: widget.imageUrl,
              fit: widget.fit,
              placeholder: widget.placeholder,
              errorWidget: widget.errorWidget,
            ),
          ),
          if (!_isPlaying && widget.showPausedBadge)
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 1.2,
                ),
              ),
              child: const Icon(
                LucideIcons.play,
                color: Colors.white,
                size: 16,
              ),
            ),
        ],
      ),
    );
  }
}
