import 'package:characters/characters.dart';

enum MessageRenderMode {
  standardBubble, // Text + emojis, or 4+ emojis (16sp, inside bubble)
  scaledBubbleEmoji, // 2 or 3 emojis alone (32sp / 28sp, inside bubble)
  soloJumboEmoji, // 1 emoji alone (52sp, no bubble)
  animatedLottie, // 1 mapped trigger emoji alone (56sp / Lottie, no bubble)
}

class EmojiAnalysisResult {
  final MessageRenderMode mode;
  final int emojiCount;
  final double fontSize;
  final bool hasBubble;
  final String? lottieAssetPath;

  const EmojiAnalysisResult({
    required this.mode,
    this.emojiCount = 0,
    this.fontSize = 16.0,
    this.hasBubble = true,
    this.lottieAssetPath,
  });
}

class EmojiMessageAnalyzer {
  // Matches emoji pictographs, regional flags, keycaps, skin tones, and ZWJ sequences.
  // Dart VM supports \p{Emoji_Presentation} / \p{Extended_Pictographic} with unicode: true.
  // ignore: valid_regexps
  static final RegExp _singleEmojiGraphemeRegex = RegExp(
    // ignore: valid_regexps
    r'^(?:[\u{1F1E6}-\u{1F1FF}]{2}|'
    r'[0-9#*]\u{FE0F}?\u{20E3}|'
    r'(?:\p{Emoji_Presentation}|\p{Extended_Pictographic})'
    r'(?:\u{FE0F}|\p{Emoji_Modifier})?'
    r'(?:\u{200D}(?:\p{Emoji_Presentation}|\p{Extended_Pictographic})(?:\u{FE0F}|\p{Emoji_Modifier})?)*)$',
    unicode: true,
  );

  static const Map<String, String> lottieEmojiMap = {
    '❤️': 'assets/emojis/lottie/2764.tgs',
    '❤': 'assets/emojis/lottie/2764.tgs',
    '😂': 'assets/emojis/lottie/1f602.tgs',
    '😭': 'assets/emojis/lottie/1f62d.tgs',
    '🔥': 'assets/emojis/lottie/1f525.tgs',
    '🥳': 'assets/emojis/lottie/1f973.tgs',
    '🎉': 'assets/emojis/lottie/1f389.tgs',
  };

  static EmojiAnalysisResult analyze(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      return const EmojiAnalysisResult(mode: MessageRenderMode.standardBubble);
    }

    // Remove whitespace between emojis so "🔥 💯" counts as 2 emojis.
    final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
    final graphemes = compact.characters;

    if (graphemes.length > 3) {
      return const EmojiAnalysisResult(mode: MessageRenderMode.standardBubble);
    }

    for (final cluster in graphemes) {
      if (!_singleEmojiGraphemeRegex.hasMatch(cluster)) {
        return const EmojiAnalysisResult(mode: MessageRenderMode.standardBubble);
      }
    }

    final count = graphemes.length;

    // Only a SINGLE emoji alone removes the chat bubble chrome.
    if (count == 1) {
      final lottiePath = lottieEmojiMap[graphemes.first];
      if (lottiePath != null) {
        return EmojiAnalysisResult(
          mode: MessageRenderMode.animatedLottie,
          emojiCount: 1,
          fontSize: 56.0,
          hasBubble: false,
          lottieAssetPath: lottiePath,
        );
      }
      return const EmojiAnalysisResult(
        mode: MessageRenderMode.soloJumboEmoji,
        emojiCount: 1,
        fontSize: 52.0,
        hasBubble: false,
      );
    }

    // 2 or 3 emojis alone stay INSIDE a standard chat bubble at a larger size.
    return EmojiAnalysisResult(
      mode: MessageRenderMode.scaledBubbleEmoji,
      emojiCount: count,
      fontSize: count == 2 ? 32.0 : 28.0,
      hasBubble: true,
    );
  }
}
