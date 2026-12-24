import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_message_metadata.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/spoiler_particle_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/voice_video_recorder_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/hybrid_attachment_sheet.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      extensions: [AppTheme.darkColors],
    ),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('ChatMessageMetadata JSON round-trip', () {
    test('serializes and deserializes all hybrid modifiers cleanly', () {
      const original = ChatMessageMetadata(
        isHd: true,
        isSpoiler: true,
        isViewOnce: true,
        isRoundVideo: false,
        isSilent: true,
        waveform: [0.2, 0.5, 0.9],
        latitude: 5.6037,
        longitude: -0.1870,
        locationLabel: 'Accra Hub',
        sharedProfileId: 'user_42',
        sharedProfileName: 'Ama',
      );

      final decoded = ChatMessageMetadata.fromDynamic(original.toJsonString());
      expect(decoded.isHd, isTrue);
      expect(decoded.isSpoiler, isTrue);
      expect(decoded.isViewOnce, isTrue);
      expect(decoded.isSilent, isTrue);
      expect(decoded.waveform?.length, 3);
      expect(decoded.waveform![2], closeTo(0.9, 0.02));
      expect(decoded.latitude, closeTo(5.6037, 0.0001));
      expect(decoded.locationLabel, 'Accra Hub');
      expect(decoded.sharedProfileId, 'user_42');
      expect(decoded.sharedProfileName, 'Ama');
    });

    test('returns empty metadata safely for null or invalid input', () {
      expect(ChatMessageMetadata.fromDynamic(null).isEmpty, isTrue);
      expect(ChatMessageMetadata.fromDynamic('not-json').isEmpty, isTrue);
    });
  });

  group('VoiceVideoRecorderBar gesture state machine', () {
    testWidgets('single tap toggles Mic <-> Round Video mode', (tester) async {
      await tester.pumpWidget(
        _wrap(
          VoiceVideoRecorderBar(
            accentColor: Colors.blue,
            enablePlatformRecorder: false,
          ),
        ),
      );

      expect(find.byIcon(LucideIcons.mic), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.mic));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.video), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.video));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.mic), findsOneWidget);
    });

    testWidgets('long press + slide left cancels; long press + swipe up locks', (
      tester,
    ) async {
      bool cancelled = false;
      RecordingPhase? lastPhase;

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 360,
            child: VoiceVideoRecorderBar(
              accentColor: Colors.blue,
              enablePlatformRecorder: false,
              onPhaseChanged: (p, _) => lastPhase = p,
              onCancelRecording: () => cancelled = true,
            ),
          ),
        ),
      );

      // 1. Long press + drag left (-100px) -> Cancel
      final micCenter = tester.getCenter(find.byIcon(LucideIcons.mic));
      final gesture1 = await tester.startGesture(micCenter);
      await tester.pump(const Duration(milliseconds: 600));
      expect(lastPhase, RecordingPhase.holding);
      await gesture1.moveBy(const Offset(-100, 0));
      await tester.pump();
      await gesture1.up();
      await tester.pump();
      expect(cancelled, isTrue);
      expect(lastPhase, RecordingPhase.idle);

      // 2. Long press + drag up (-90px) -> Locked Hands-Free Deck
      final gesture2 = await tester.startGesture(
        tester.getCenter(find.byIcon(LucideIcons.mic)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesture2.moveBy(const Offset(0, -90));
      await tester.pump();
      await gesture2.up();
      await tester.pump();
      expect(lastPhase, RecordingPhase.locked);
      expect(find.byIcon(LucideIcons.pause), findsOneWidget);
    });
  });

  group('HybridAttachmentSheet multi-select & modifiers', () {
    testWidgets('shows View Once for 1 item, hides it for 2+ items, and sends payload', (
      tester,
    ) async {
      HybridMediaSelectionPayload? sent;

      await tester.pumpWidget(
        _wrap(
          HybridAttachmentSheet(
            testAssetIds: const ['img_1', 'img_2', 'img_3'],
            testThumbnailBuilder: (_, id) => ColoredBox(
              key: ValueKey('thumb_$id'),
              color: Colors.blueGrey,
            ),
            onOpenCamera: () {},
            onPickSystemGallery: () {},
            onSelectCategory: (_) {},
            onSendMedia: (p) => sent = p,
          ),
        ),
      );

      // Initially category tabs are visible
      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text('File'), findsOneWidget);
      expect(find.text('Location'), findsOneWidget);

      // Select 1 item -> HD, Spoiler, and View Once appear
      await tester.tap(find.byKey(const ValueKey('thumb_img_1')));
      await tester.pumpAndSettle();
      expect(find.text('HD'), findsOneWidget);
      expect(find.text('Spoiler'), findsOneWidget);
      expect(find.text('View Once'), findsOneWidget);

      // Select 2nd item -> View Once hides automatically
      await tester.tap(find.byKey(const ValueKey('thumb_img_2')));
      await tester.pumpAndSettle();
      expect(find.text('View Once'), findsNothing);

      // Toggle HD & Spoiler and send
      await tester.tap(find.text('HD'));
      await tester.tap(find.text('Spoiler'));
      await tester.pump();
      await tester.tap(
        find
            .ancestor(
              of: find.byIcon(LucideIcons.send),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      await tester.pumpAndSettle();

      expect(sent, isNotNull);
      expect(sent!.items.length, 2);
      expect(sent!.isHd, isTrue);
      expect(sent!.isSpoiler, isTrue);
      expect(sent!.isViewOnce, isFalse);
    });
  });

  group('SpoilerParticleOverlay', () {
    testWidgets('obscures child until tapped to reveal', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 200,
            height: 200,
            child: SpoilerParticleOverlay(
              enabled: true,
              child: ColoredBox(color: Colors.green),
            ),
          ),
        ),
      );

      expect(find.text('Tap to reveal'), findsOneWidget);
      await tester.tap(find.text('Tap to reveal'));
      await tester.pump();
      expect(find.text('Tap to reveal'), findsNothing);
    });
  });
}
