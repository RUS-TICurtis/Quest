import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';

/// Renders an instant blurred micro-thumbnail directly from a Base64-encoded
/// ~16×16 JPEG string with zero network calls.
class MicroThumbnailPreview extends StatefulWidget {
  final String base64Thumbnail;
  final BoxFit fit;
  final double sigma;

  const MicroThumbnailPreview({
    super.key,
    required this.base64Thumbnail,
    this.fit = BoxFit.cover,
    this.sigma = 6.0,
  });

  @override
  State<MicroThumbnailPreview> createState() => _MicroThumbnailPreviewState();
}

class _MicroThumbnailPreviewState extends State<MicroThumbnailPreview> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(covariant MicroThumbnailPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.base64Thumbnail != widget.base64Thumbnail) {
      _decode();
    }
  }

  void _decode() {
    try {
      _bytes = base64Decode(widget.base64Thumbnail);
    } catch (_) {
      _bytes = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null || bytes.isEmpty) {
      return const ColoredBox(color: Colors.black26);
    }
    return ClipRect(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: widget.sigma,
          sigmaY: widget.sigma,
        ),
        child: Image.memory(
          bytes,
          fit: widget.fit,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}
