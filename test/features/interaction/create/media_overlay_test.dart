import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/widgets/media_overlay_content.dart';
import 'package:quest/core/widgets/per_line_pill_painter.dart';
import 'package:quest/features/interaction/create/presentation/widgets/edit/caption_snap_guides.dart';
import 'package:quest/features/interaction/create/presentation/widgets/edit/draggable_media_overlay.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('MediaOverlayItem JSON round-trip & legacy compatibility', () {
    test('serializes and deserializes styleMode and coordinates cleanly', () {
      const item = MediaOverlayItem(
        id: 'c1',
        type: MediaOverlayType.caption,
        text: 'Quest Run!',
        x: 0.42,
        y: 0.65,
        scale: 1.4,
        rotation: 0.25,
        color: Colors.white,
        styleMode: CaptionStyleMode.neon,
      );

      final parsed = MediaOverlayItem.fromJson(item.toJson());
      expect(parsed.id, 'c1');
      expect(parsed.type, MediaOverlayType.caption);
      expect(parsed.text, 'Quest Run!');
      expect(parsed.x, closeTo(0.42, 0.0001));
      expect(parsed.y, closeTo(0.65, 0.0001));
      expect(parsed.scale, closeTo(1.4, 0.0001));
      expect(parsed.rotation, closeTo(0.25, 0.0001));
      expect(parsed.styleMode, CaptionStyleMode.neon);
    });

    test('maps legacy styleIndex 0/1/2 cleanly when styleMode is absent', () {
      expect(
        MediaOverlayItem.fromJson({'text': 'A', 'styleIndex': 0}).styleMode,
        CaptionStyleMode.solidPill,
      );
      expect(
        MediaOverlayItem.fromJson({'text': 'B', 'styleIndex': 1}).styleMode,
        CaptionStyleMode.translucentPill,
      );
      expect(
        MediaOverlayItem.fromJson({'text': 'C', 'styleIndex': 2}).styleMode,
        CaptionStyleMode.outlineOnly,
      );
    });

    test('CreatorVideo and StoryItem parse overlay_items safely', () {
      final videoWithOverlays = CreatorVideo.fromJson({
        'id': 'v1',
        'user_id': 'u1',
        'video_url': 'https://stream.mux.com/abc.m3u8',
        'overlay_items': [
          {'id': 'o1', 'type': 'caption', 'text': 'Hello', 'styleMode': 'typewriter'},
        ],
      });
      expect(videoWithOverlays.overlayItems, hasLength(1));
      expect(
        videoWithOverlays.overlayItems.first.styleMode,
        CaptionStyleMode.typewriter,
      );

      final videoWithoutOverlays = CreatorVideo.fromJson({
        'id': 'v2',
        'user_id': 'u1',
        'video_url': 'https://stream.mux.com/def.m3u8',
      });
      expect(videoWithoutOverlays.overlayItems, isEmpty);

      final story = StoryItem.fromJson({
        'id': 's1',
        'authorName': 'Curtis',
        'overlay_items': [
          {'id': 's_o1', 'type': 'sticker', 'text': '🔥', 'x': 0.5, 'y': 0.3},
        ],
      });
      expect(story.overlayItems, hasLength(1));
      expect(story.overlayItems.first.type, MediaOverlayType.sticker);
    });
  });

  group('MediaOverlayContent widget rendering', () {
    testWidgets('renders all 6 CaptionStyleModes and applies black text on white solidPill', (tester) async {
      for (final mode in CaptionStyleMode.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: MediaOverlayContent(
                  item: MediaOverlayItem(
                    id: mode.name,
                    type: MediaOverlayType.caption,
                    text: 'Mode ${mode.label}',
                    color: Colors.white,
                    styleMode: mode,
                  ),
                ),
              ),
            ),
          ),
        );

        if (mode == CaptionStyleMode.solidPill ||
            mode == CaptionStyleMode.translucentPill) {
          final pill = tester.widget<PerLinePillText>(
            find.byType(PerLinePillText),
          );
          expect(pill.text, 'Mode ${mode.label}');
          if (mode == CaptionStyleMode.solidPill) {
            expect(pill.style.color, Colors.black);
          }
        } else {
          final textWidget =
              tester.widget<Text>(find.text('Mode ${mode.label}'));
          expect(textWidget.data, 'Mode ${mode.label}');
        }
      }
    });
  });

  group('DraggableMediaOverlay gestures & snapping', () {
    testWidgets('locks classicBar to vertical-only drag and deletes when released over trash', (tester) async {
      MediaOverlayItem? lastChanged;
      var deleted = false;
      final snapNotifier = ValueNotifier<SnapGuideState>(SnapGuideState.none);
      addTearDown(snapNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 800,
              child: Stack(
                children: [
                  DraggableMediaOverlay(
                    item: const MediaOverlayItem(
                      id: 'bar1',
                      type: MediaOverlayType.caption,
                      text: 'Classic Snap',
                      x: 0.5,
                      y: 0.5,
                      styleMode: CaptionStyleMode.classicBar,
                    ),
                    canvasSize: const Size(400, 800),
                    snapGuidesNotifier: snapNotifier,
                    onChanged: (updated) => lastChanged = updated,
                    onDelete: () => deleted = true,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Drag horizontally + slightly vertically -> x must stay locked at 0.5
      await tester.drag(find.text('Classic Snap'), const Offset(120, -100));
      await tester.pumpAndSettle();
      expect(deleted, isFalse);
      expect(lastChanged?.x, 0.5);
      expect(lastChanged!.y, lessThan(0.5));

      // Drag down into trash zone (y > 0.85) -> triggers onDelete
      await tester.drag(find.text('Classic Snap'), const Offset(0, 450));
      await tester.pumpAndSettle();
      expect(deleted, isTrue);
    });
  });
}
