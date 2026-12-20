import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/messaging/domain/emoji_message_helper.dart';

void main() {
  group('EmojiMessageAnalyzer', () {
    test('single mapped emoji uses animatedLottie without bubble', () {
      final result = EmojiMessageAnalyzer.analyze('❤️');
      expect(result.mode, MessageRenderMode.animatedLottie);
      expect(result.emojiCount, 1);
      expect(result.hasBubble, isFalse);
      expect(result.fontSize, 56.0);
      expect(result.lottieAssetPath, 'assets/lottie/heart_beat.json');
    });

    test('single unmapped emoji uses soloJumboEmoji without bubble', () {
      final result = EmojiMessageAnalyzer.analyze('😎');
      expect(result.mode, MessageRenderMode.soloJumboEmoji);
      expect(result.emojiCount, 1);
      expect(result.hasBubble, isFalse);
      expect(result.fontSize, 52.0);
    });

    test('ZWJ family sequence counts as 1 emoji without bubble', () {
      final result = EmojiMessageAnalyzer.analyze('👨‍👩‍👧‍👦');
      expect(result.emojiCount, 1);
      expect(result.hasBubble, isFalse);
      expect(result.mode, MessageRenderMode.soloJumboEmoji);
    });

    test('skin-tone emoji counts as 1 emoji without bubble', () {
      final result = EmojiMessageAnalyzer.analyze('👍🏽');
      expect(result.emojiCount, 1);
      expect(result.hasBubble, isFalse);
      expect(result.mode, MessageRenderMode.soloJumboEmoji);
    });

    test('regional flag counts as 1 emoji without bubble', () {
      final result = EmojiMessageAnalyzer.analyze('🇺🇸');
      expect(result.emojiCount, 1);
      expect(result.hasBubble, isFalse);
      expect(result.mode, MessageRenderMode.soloJumboEmoji);
    });

    test('2 spaced emojis stay inside bubble at 32sp', () {
      final result = EmojiMessageAnalyzer.analyze('🔥 💯');
      expect(result.mode, MessageRenderMode.scaledBubbleEmoji);
      expect(result.emojiCount, 2);
      expect(result.hasBubble, isTrue);
      expect(result.fontSize, 32.0);
    });

    test('3 emojis stay inside bubble at 28sp', () {
      final result = EmojiMessageAnalyzer.analyze('😀😀😀');
      expect(result.mode, MessageRenderMode.scaledBubbleEmoji);
      expect(result.emojiCount, 3);
      expect(result.hasBubble, isTrue);
      expect(result.fontSize, 28.0);
    });

    test('4+ emojis revert to standardBubble at 16sp', () {
      final result = EmojiMessageAnalyzer.analyze('😀😀😀😀');
      expect(result.mode, MessageRenderMode.standardBubble);
      expect(result.hasBubble, isTrue);
      expect(result.fontSize, 16.0);
    });

    test('mixed text and emoji revert to standardBubble at 16sp', () {
      final result = EmojiMessageAnalyzer.analyze('hi ❤️');
      expect(result.mode, MessageRenderMode.standardBubble);
      expect(result.hasBubble, isTrue);
      expect(result.fontSize, 16.0);
    });
  });
}
