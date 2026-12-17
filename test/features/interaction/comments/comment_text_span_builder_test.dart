import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/comments/presentation/widgets/comment_text_span_builder.dart';

void main() {
  group('buildCommentTextSpans', () {
    const baseStyle = TextStyle(color: Colors.white, fontSize: 14);
    const accent = Colors.blue;

    test('highlights @mentions and #hashtags while keeping URLs plain non-clickable', () {
      final tappedMentions = <String>[];
      final tappedTags = <String>[];
      final disposables = <TapGestureRecognizer>[];

      final spans = buildCommentTextSpans(
        text: 'Shoutout @curtis_dev check https://example.com/#frag and #quest_2026!',
        baseStyle: baseStyle,
        accentColor: accent,
        onMentionTap: tappedMentions.add,
        onHashtagTap: tappedTags.add,
        disposables: disposables,
      );

      final textSpans = spans.whereType<TextSpan>().toList();

      final mentionSpan = textSpans.firstWhere((s) => s.text == '@curtis_dev');
      expect(mentionSpan.style?.color, accent);
      expect(mentionSpan.recognizer, isNotNull);

      final urlSpan = textSpans.firstWhere((s) => s.text == 'https://example.com/#frag');
      expect(urlSpan.style?.color, baseStyle.color);
      expect(urlSpan.recognizer, isNull);

      final tagSpan = textSpans.firstWhere((s) => s.text == '#quest_2026');
      expect(tagSpan.style?.color, accent);
      expect(tagSpan.recognizer, isNotNull);

      // Simulate tap callbacks
      (mentionSpan.recognizer! as TapGestureRecognizer).onTap?.call();
      (tagSpan.recognizer! as TapGestureRecognizer).onTap?.call();
      expect(tappedMentions, ['curtis_dev']);
      expect(tappedTags, ['quest_2026']);

      for (final d in disposables) {
        d.dispose();
      }
    });
  });
}
