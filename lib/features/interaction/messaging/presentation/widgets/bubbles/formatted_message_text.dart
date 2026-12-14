import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/domain/text_entity_parser.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Renders chat message text with TDLib-style [TextEntity] spans (bold, italic,
/// strikethrough, inline code, clickable URLs, and clickable `@mentions`),
/// while preserving active [searchQuery] highlighting.
class FormattedMessageText extends StatefulWidget {
  final String text;
  final bool isMeSender;
  final String? searchQuery;

  const FormattedMessageText({
    super.key,
    required this.text,
    required this.isMeSender,
    this.searchQuery,
  });

  @override
  State<FormattedMessageText> createState() => _FormattedMessageTextState();
}

class _FormattedMessageTextState extends State<FormattedMessageText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  Future<void> _openUrl(String rawUrl) async {
    HapticFeedback.lightImpact();
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $rawUrl')),
      );
    }
  }

  Future<void> _openMentionProfile(String username) async {
    HapticFeedback.lightImpact();
    final clean = username.trim();
    if (clean.isEmpty) return;
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('id')
          .ilike('username', clean)
          .maybeSingle();
      if (!mounted) return;
      final userId = row?['id']?.toString();
      if (userId != null && userId.isNotEmpty) {
        context.push('/profile/$userId');
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No profile found for @$clean')),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not look up @$clean')),
        );
      }
    }
  }

  List<InlineSpan> _buildHighlightedSpans({
    required String segment,
    required TextStyle baseStyle,
    required Color highlightBg,
    required Color highlightFg,
    TapGestureRecognizer? recognizer,
  }) {
    final query = widget.searchQuery?.trim() ?? '';
    if (query.isEmpty) {
      return [
        TextSpan(text: segment, style: baseStyle, recognizer: recognizer),
      ];
    }

    final lowerSeg = segment.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <InlineSpan>[];
    var start = 0;

    while (true) {
      final idx = lowerSeg.indexOf(lowerQuery, start);
      if (idx == -1) {
        if (start < segment.length) {
          spans.add(
            TextSpan(
              text: segment.substring(start),
              style: baseStyle,
              recognizer: recognizer,
            ),
          );
        }
        break;
      }
      if (idx > start) {
        spans.add(
          TextSpan(
            text: segment.substring(start, idx),
            style: baseStyle,
            recognizer: recognizer,
          ),
        );
      }
      spans.add(
        TextSpan(
          text: segment.substring(idx, idx + query.length),
          style: baseStyle.copyWith(
            backgroundColor: highlightBg,
            color: highlightFg,
            fontWeight: FontWeight.bold,
          ),
          recognizer: recognizer,
        ),
      );
      start = idx + query.length;
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final colors = context.colors;
    final entities = TextEntityParser.parse(widget.text);

    final baseColor = widget.isMeSender ? Colors.white : colors.textPrimary;
    final linkColor =
        widget.isMeSender ? Colors.white : colors.skyBlue;
    final codeBg = widget.isMeSender
        ? Colors.black.withValues(alpha: 0.22)
        : colors.surface;
    final highlightBg = colors.gold.withValues(alpha: 0.85);
    const highlightFg = Colors.black;

    final baseStyle = TextStyle(
      color: baseColor,
      fontSize: 15,
      height: 1.35,
    );

    final spans = <InlineSpan>[];
    for (final entity in entities) {
      TapGestureRecognizer? recognizer;
      late final TextStyle style;

      switch (entity.type) {
        case TextEntityType.plain:
          style = baseStyle;
        case TextEntityType.bold:
          style = baseStyle.copyWith(fontWeight: FontWeight.w700);
        case TextEntityType.italic:
          style = baseStyle.copyWith(fontStyle: FontStyle.italic);
        case TextEntityType.strikethrough:
          style = baseStyle.copyWith(decoration: TextDecoration.lineThrough);
        case TextEntityType.code:
          style = baseStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: 13.5,
            backgroundColor: codeBg,
          );
        case TextEntityType.url:
          style = baseStyle.copyWith(
            color: linkColor,
            decoration: TextDecoration.underline,
            decorationColor: linkColor,
          );
          final target = entity.value ?? entity.text;
          recognizer = TapGestureRecognizer()..onTap = () => _openUrl(target);
          _recognizers.add(recognizer);
        case TextEntityType.mention:
          style = baseStyle.copyWith(
            color: linkColor,
            fontWeight: FontWeight.w600,
          );
          final username = entity.value ?? entity.text.replaceFirst('@', '');
          recognizer = TapGestureRecognizer()
            ..onTap = () => _openMentionProfile(username);
          _recognizers.add(recognizer);
      }

      spans.addAll(
        _buildHighlightedSpans(
          segment: entity.text,
          baseStyle: style,
          highlightBg: highlightBg,
          highlightFg: highlightFg,
          recognizer: recognizer,
        ),
      );
    }

    return Text.rich(TextSpan(children: spans));
  }
}
