import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Tokenizes comment body text so `@mentions` and `#hashtags` are highlighted
/// in [accentColor] (and optionally tappable), while URLs remain strictly plain
/// non-clickable text.
List<InlineSpan> buildCommentTextSpans({
  required String text,
  required TextStyle baseStyle,
  required Color accentColor,
  ValueChanged<String>? onMentionTap,
  ValueChanged<String>? onHashtagTap,
  List<TapGestureRecognizer>? disposables,
}) {
  if (text.isEmpty) return const [];

  // Match URLs first so `@` or `#` inside a URL (e.g. fragments or emails)
  // are kept strictly as plain non-clickable text.
  final tokenRegex = RegExp(
    r'(https?://\S+|www\.\S+)|((?:^|(?<=\s))@[A-Za-z0-9_]{1,30})|((?:^|(?<=\s))#[A-Za-z0-9_]{1,50})',
  );

  final spans = <InlineSpan>[];
  var cursor = 0;

  for (final match in tokenRegex.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(TextSpan(
        text: text.substring(cursor, match.start),
        style: baseStyle,
      ));
    }

    final urlGroup = match.group(1);
    final mentionGroup = match.group(2);
    final hashtagGroup = match.group(3);

    if (urlGroup != null) {
      // URLs stay plain non-clickable text by design
      spans.add(TextSpan(text: urlGroup, style: baseStyle));
    } else if (mentionGroup != null) {
      TapGestureRecognizer? recognizer;
      if (onMentionTap != null) {
        recognizer = TapGestureRecognizer()
          ..onTap = () => onMentionTap(mentionGroup.substring(1));
        disposables?.add(recognizer);
      }
      spans.add(TextSpan(
        text: mentionGroup,
        style: baseStyle.copyWith(
          color: accentColor,
          fontWeight: FontWeight.w600,
        ),
        recognizer: recognizer,
      ));
    } else if (hashtagGroup != null) {
      TapGestureRecognizer? recognizer;
      if (onHashtagTap != null) {
        recognizer = TapGestureRecognizer()
          ..onTap = () => onHashtagTap(hashtagGroup.substring(1));
        disposables?.add(recognizer);
      }
      spans.add(TextSpan(
        text: hashtagGroup,
        style: baseStyle.copyWith(
          color: accentColor,
          fontWeight: FontWeight.w600,
        ),
        recognizer: recognizer,
      ));
    }

    cursor = match.end;
  }

  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }

  return spans;
}

/// Comment body widget with 4-line truncation, `...more` toggle, and
/// `@mention` / `#hashtag` highlighting.
class ExpandableCommentBody extends StatefulWidget {
  final String text;
  final ValueChanged<String>? onMentionTap;
  final ValueChanged<String>? onHashtagTap;
  final int maxLines;

  const ExpandableCommentBody({
    super.key,
    required this.text,
    this.onMentionTap,
    this.onHashtagTap,
    this.maxLines = 4,
  });

  @override
  State<ExpandableCommentBody> createState() => _ExpandableCommentBodyState();
}

class _ExpandableCommentBodyState extends State<ExpandableCommentBody> {
  bool _expanded = false;
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final colors = context.colors;
    final baseStyle = TextStyle(
      color: colors.textPrimary,
      fontSize: 14,
      height: 1.35,
    );

    final spans = buildCommentTextSpans(
      text: widget.text,
      baseStyle: baseStyle,
      accentColor: colors.questBlue,
      onMentionTap: widget.onMentionTap,
      onHashtagTap: widget.onHashtagTap,
      disposables: _recognizers,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(style: baseStyle, children: spans),
          maxLines: widget.maxLines,
          textDirection: Directionality.of(context),
        )..layout(maxWidth: constraints.maxWidth);

        final isOverflowing = painter.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(style: baseStyle, children: spans),
              maxLines: _expanded ? null : widget.maxLines,
              overflow:
                  _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            if (isOverflowing)
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    _expanded ? 'Show less' : 'more',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
