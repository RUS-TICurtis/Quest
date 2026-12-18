import 'package:flutter/material.dart';

/// Parses WhatsApp-style inline markdown tokens (`*bold*`, `_italic_`,
/// `~strikethrough~`, and ```` ```monospace``` ````) into styled [TextSpan]s.
///
/// When [preserveMarkers] is `true` (live editing mode), delimiter characters
/// remain in the string with dimmed opacity so cursor/selection offsets never
/// shift while typing.
TextSpan buildInlineMarkdownSpan(
  String text,
  TextStyle baseStyle, {
  bool preserveMarkers = false,
}) {
  if (text.isEmpty) return TextSpan(text: '', style: baseStyle);

  final pattern = RegExp(
    r'(```[^`\n]+```|\*[^*\n]+\*|_[^_\n]+_|~[^~\n]+~)',
  );

  final children = <InlineSpan>[];
  final markerStyle = baseStyle.copyWith(
    color: (baseStyle.color ?? Colors.white).withValues(alpha: 0.35),
  );

  int cursor = 0;
  for (final match in pattern.allMatches(text)) {
    if (match.start > cursor) {
      children.add(
        TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
      );
    }

    final token = match.group(0)!;
    String marker;
    String inner;
    TextStyle styled;

    if (token.startsWith('```') && token.endsWith('```') && token.length > 6) {
      marker = '```';
      inner = token.substring(3, token.length - 3);
      styled = baseStyle.copyWith(
        fontFamily: 'monospace',
        letterSpacing: 0.3,
      );
    } else if (token.startsWith('*') && token.endsWith('*')) {
      marker = '*';
      inner = token.substring(1, token.length - 1);
      styled = baseStyle.copyWith(fontWeight: FontWeight.w700);
    } else if (token.startsWith('_') && token.endsWith('_')) {
      marker = '_';
      inner = token.substring(1, token.length - 1);
      styled = baseStyle.copyWith(fontStyle: FontStyle.italic);
    } else {
      marker = '~';
      inner = token.substring(1, token.length - 1);
      styled = baseStyle.copyWith(decoration: TextDecoration.lineThrough);
    }

    if (preserveMarkers) {
      children.add(TextSpan(text: marker, style: markerStyle));
      children.add(TextSpan(text: inner, style: styled));
      children.add(TextSpan(text: marker, style: markerStyle));
    } else {
      children.add(TextSpan(text: inner, style: styled));
    }

    cursor = match.end;
  }

  if (cursor < text.length) {
    children.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }

  return TextSpan(style: baseStyle, children: children);
}

/// [TextEditingController] that renders live WhatsApp-style inline markdown
/// (`*bold*`, `_italic_`, `~strike~`, ```` ```mono``` ````) directly inside
/// the input field while keeping exact character indices intact for editing.
class InlineMarkdownEditingController extends TextEditingController {
  InlineMarkdownEditingController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final effectiveStyle = style ?? const TextStyle(color: Colors.white);
    return buildInlineMarkdownSpan(
      text,
      effectiveStyle,
      preserveMarkers: true,
    );
  }
}
