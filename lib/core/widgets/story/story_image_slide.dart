import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Load-gated image slide for Story playback.
///
/// - Pauses the story timer via [onLoadingChanged] while downloading/decoding
///   so the full >= 7s duration only begins once the first frame paints.
/// - Uses [CachedNetworkImage] for remote URLs and [FileImage] for local files.
/// - Adapts framing: full-bleed `BoxFit.cover` on narrow portrait phones, and
///   `BoxFit.contain` over a subtle dark ambient gradient on wide/desktop viewports.
/// - On load failure, keeps the timer paused and renders a Retry button instead
///   of flashing or auto-skipping.
class StoryImageSlide extends StatefulWidget {
  final String? imageUrl;
  final String? localFilePath;
  final ImageProvider? imageProvider;
  final BoxFit? explicitFit;
  final ValueChanged<bool>? onLoadingChanged;

  const StoryImageSlide({
    super.key,
    this.imageUrl,
    this.localFilePath,
    this.imageProvider,
    this.explicitFit,
    this.onLoadingChanged,
  });

  @override
  State<StoryImageSlide> createState() => _StoryImageSlideState();
}

class _StoryImageSlideState extends State<StoryImageSlide> {
  bool _loaded = false;
  bool _hasError = false;
  int _retryNonce = 0;

  @override
  void initState() {
    super.initState();
    // Hold the story timer until the first frame actually paints.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_loaded) {
        widget.onLoadingChanged?.call(true);
      }
    });
  }

  @override
  void dispose() {
    // Release any loading lock if the user skips away mid-download.
    if (!_loaded) {
      widget.onLoadingChanged?.call(false);
    }
    super.dispose();
  }

  void _markLoaded() {
    if (_loaded) return;
    _loaded = true;
    _hasError = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onLoadingChanged?.call(false);
      }
    });
  }

  void _markError() {
    if (_hasError) return;
    _hasError = true;
    _loaded = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // Keep timer paused while error state is shown so the story doesn't flash.
        widget.onLoadingChanged?.call(true);
        setState(() {});
      }
    });
  }

  void _retry() {
    HapticFeedback.selectionClick();
    setState(() {
      _hasError = false;
      _loaded = false;
      _retryNonce++;
    });
    widget.onLoadingChanged?.call(true);
  }

  BoxFit _resolveFit(BuildContext context) {
    if (widget.explicitFit != null) return widget.explicitFit!;
    final size = MediaQuery.sizeOf(context);
    final aspect = size.height > 0 ? size.width / size.height : 0.56;
    // Tall mobile portrait viewport -> full-bleed cover; tablet/desktop -> contain.
    return aspect < 0.72 ? BoxFit.cover : BoxFit.contain;
  }

  @override
  Widget build(BuildContext context) {
    final fit = _resolveFit(context);

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.center,
          radius: 1.15,
          colors: [Color(0xFF171C24), Color(0xFF000000)],
        ),
      ),
      child: _hasError
          ? _buildErrorView()
          : _buildImageBody(fit),
    );
  }

  Widget _buildImageBody(BoxFit fit) {
    final provider = _resolveProvider();
    if (provider == null) {
      _markError();
      return _buildErrorView();
    }

    return SizedBox.expand(
      child: Image(
        key: ValueKey('story_img_${widget.imageUrl ?? widget.localFilePath}_$_retryNonce'),
        image: provider,
        fit: fit,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) {
            _markLoaded();
            return child;
          }
          return const Center(
            child: CircularProgressIndicator(
              color: Colors.white70,
              strokeWidth: 2.2,
            ),
          );
        },
        errorBuilder: (_, _, _) {
          _markError();
          return _buildErrorView();
        },
      ),
    );
  }

  ImageProvider? _resolveProvider() {
    if (widget.imageProvider != null) return widget.imageProvider;
    if (widget.localFilePath != null && widget.localFilePath!.isNotEmpty) {
      return FileImage(File(widget.localFilePath!));
    }
    if (widget.imageUrl != null && widget.imageUrl!.isNotEmpty) {
      return CachedNetworkImageProvider(widget.imageUrl!);
    }
    return null;
  }

  Widget _buildErrorView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            LucideIcons.imageOff,
            color: Colors.white54,
            size: 40,
          ),
          const SizedBox(height: 10),
          const Text(
            'Could not load photo',
            style: TextStyle(color: Colors.white70, fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _retry,
            icon: const Icon(LucideIcons.rotateCw, color: Colors.white, size: 16),
            label: const Text('Retry', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
