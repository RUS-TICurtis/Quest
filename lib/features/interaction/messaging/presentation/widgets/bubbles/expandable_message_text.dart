import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/formatted_message_text.dart';

/// Truncates messages exceeding 150 words with a WhatsApp-style "Read more"
/// / "Show less" toggle.
class ExpandableMessageText extends StatefulWidget {
  final String text;
  final bool isMeSender;
  final String? searchQuery;

  const ExpandableMessageText({
    super.key,
    required this.text,
    required this.isMeSender,
    this.searchQuery,
  });

  @override
  State<ExpandableMessageText> createState() => _ExpandableMessageTextState();
}

class _ExpandableMessageTextState extends State<ExpandableMessageText> {
  static const int _wordLimit = 150;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final matches = RegExp(r'\S+').allMatches(widget.text).toList();
    if (matches.length <= _wordLimit) {
      return FormattedMessageText(
        text: widget.text,
        isMeSender: widget.isMeSender,
        searchQuery: widget.searchQuery,
      );
    }

    final displayText = _expanded
        ? widget.text
        : '${widget.text.substring(0, matches[_wordLimit - 1].end)}…';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FormattedMessageText(
          text: displayText,
          isMeSender: widget.isMeSender,
          searchQuery: widget.searchQuery,
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Text(
            _expanded ? 'Show less' : 'Read more',
            style: TextStyle(
              color: widget.isMeSender
                  ? Colors.white
                  : context.colors.questBlue,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
