import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/widgets/quest_story_view.dart' as sv;
import 'package:quest/features/interaction/stories/data/stories_provider.dart';

void main() {
  group('StoryItem.inferMediaType (Image-Flash Regression)', () {
    test('classifies Cloudinary photo URL stored in video_url as image', () {
      final item = StoryItem(
        id: 'story_photo_1',
        authorName: 'Curtis',
        videoUrl: 'https://res.cloudinary.com/demo/image/upload/v123/photo.png',
      );
      expect(item.mediaType, StoryMediaType.image);
      expect(item.resolvedDuration, const Duration(seconds: 7));
    });

    test('classifies signed .jpg URL with query params as image', () {
      final type = StoryItem.inferMediaType(
        videoUrl: 'https://cdn.example.com/stories/pic.jpg?token=abc123',
      );
      expect(type, StoryMediaType.image);
    });

    test('classifies Mux playback ID and .mp4/.m3u8 URLs as video', () {
      expect(
        StoryItem.inferMediaType(muxPlaybackId: 'abc123mux'),
        StoryMediaType.video,
      );
      expect(
        StoryItem.inferMediaType(
          videoUrl: 'https://cdn.example.com/clip.mp4?dl=1',
        ),
        StoryMediaType.video,
      );
      expect(
        StoryItem.inferMediaType(
          videoUrl: 'https://stream.mux.com/xyz.m3u8',
        ),
        StoryMediaType.video,
      );
    });

    test('classifies empty-media story as text with dynamic 5s-12s duration', () {
      final shortText = StoryItem(
        id: 'text_1',
        authorName: 'Curtis',
        caption: 'Hello world',
      );
      expect(shortText.mediaType, StoryMediaType.text);
      expect(shortText.resolvedDuration, const Duration(seconds: 5));

      final longText = StoryItem(
        id: 'text_2',
        authorName: 'Curtis',
        caption: 'A' * 300,
      );
      expect(longText.resolvedDuration, const Duration(seconds: 12));
    });

    test('extends image duration past 7s up to 10s for long captions', () {
      final longCaptionImg = StoryItem(
        id: 'img_long',
        authorName: 'Curtis',
        content: 'https://cdn.example.com/pic.webp',
        caption: 'B' * 260,
      );
      expect(longCaptionImg.mediaType, StoryMediaType.image);
      expect(longCaptionImg.resolvedDuration, const Duration(seconds: 10));
    });
  });

  group('StoryView Load-Gating, External Clock & Seen Threshold', () {
    testWidgets('holds progress while loading and fires seen at >= 25%', (
      tester,
    ) async {
      final controller = sv.StoryController();
      addTearDown(controller.dispose);

      int seenCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: sv.StoryView(
              controller: controller,
              storyItems: [
                sv.StoryItem(
                  const ColoredBox(color: Colors.blue),
                  duration: const Duration(seconds: 8),
                ),
              ],
              onStorySeenThreshold: (_, _) => seenCount++,
            ),
          ),
        ),
      );

      // Pause via load-gating before progress crosses 25%
      controller.setLoading(true);
      await tester.pump(const Duration(seconds: 4));
      expect(seenCount, 0);

      // Release load-gate: timer resumes and crosses 25% (2s of 8s)
      controller.setLoading(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2200));
      expect(seenCount, 1);
    });

    testWidgets('external clock drives progress directly without drift', (
      tester,
    ) async {
      final controller = sv.StoryController();
      addTearDown(controller.dispose);

      int seenCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: sv.StoryView(
              controller: controller,
              storyItems: [
                sv.StoryItem(
                  const ColoredBox(color: Colors.black),
                  duration: const Duration(seconds: 60),
                ),
              ],
              onStorySeenThreshold: (_, _) => seenCount++,
            ),
          ),
        ),
      );

      controller.setExternalClock(true);
      controller.reportMediaProgress(0.10);
      await tester.pump();
      expect(seenCount, 0);

      controller.reportMediaProgress(0.30);
      await tester.pump();
      expect(seenCount, 1);

      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, closeTo(0.30, 0.01));
    });
  });
}
