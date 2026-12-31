import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Custom inline SVG Home icon (outline & filled) for the app navigation bar
/// and desktop rail, matching Phosphor's rounded house geometry with zero extra
/// icon-font bundle overhead.
class HomeNavIcon extends StatelessWidget {
  final bool filled;
  final double? size;
  final Color? color;

  const HomeNavIcon({
    super.key,
    required this.filled,
    this.size,
    this.color,
  });

  static const String _outlineSvg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">'
      '<path d="M219.31,108.68l-80-80a16,16,0,0,0-22.62,0l-80,80'
      'A15.87,15.87,0,0,0,32,120v96a8,8,0,0,0,8,8h64a8,8,0,0,0,8-8'
      'V160h32v56a8,8,0,0,0,8,8h64a8,8,0,0,0,8-8V120'
      'A15.87,15.87,0,0,0,219.31,108.68Z'
      'M208,208H160V152a8,8,0,0,0-8-8H104a8,8,0,0,0-8,8v56H48V120l80-80,80,80Z"/>'
      '</svg>';

  // Same outer contour as _outlineSvg with the inner cutout subpath removed,
  // preserving the rounded door opening while filling the house solid.
  static const String _filledSvg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">'
      '<path d="M219.31,108.68l-80-80a16,16,0,0,0-22.62,0l-80,80'
      'A15.87,15.87,0,0,0,32,120v96a8,8,0,0,0,8,8h64a8,8,0,0,0,8-8'
      'V160h32v56a8,8,0,0,0,8,8h64a8,8,0,0,0,8-8V120'
      'A15.87,15.87,0,0,0,219.31,108.68Z"/>'
      '</svg>';

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final resolvedSize = size ?? iconTheme.size ?? 24;
    final resolvedColor = color ?? iconTheme.color ?? Colors.white;

    return SvgPicture.string(
      filled ? _filledSvg : _outlineSvg,
      width: resolvedSize,
      height: resolvedSize,
      colorFilter: ColorFilter.mode(resolvedColor, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }
}
