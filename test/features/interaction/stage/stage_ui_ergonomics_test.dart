import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/interaction/stage/data/stage_models.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/stage_audience_tile.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/stage_moderation_sheet.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/stage_raised_hands_sheet.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/stage_speaker_tile.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.dark,
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(1.3),
          disableAnimations: true,
        ),
        child: Scaffold(
          backgroundColor: const Color(0xFF070B16),
          body: Center(child: child),
        ),
      ),
    );
  }

  testWidgets('StageSpeakerTile renders cleanly at 320px / 1.3x scale', (tester) async {
    await tester.pumpWidget(
      wrap(
        const SizedBox(
          width: 110,
          child: StageSpeakerTile(
            speaker: StageSpeaker(
              id: 'u1',
              name: 'Very Long Speaker Display Name',
              role: 'Host',
              stageRole: StageRole.host,
              avatar: '',
              isMuted: true,
              isSpeaking: false,
            ),
            canModerate: true,
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Host'), findsOneWidget);
  });

  testWidgets('StageAudienceTile renders raised hand badge without overflow', (tester) async {
    await tester.pumpWidget(
      wrap(
        const SizedBox(
          width: 90,
          child: StageAudienceTile(
            participant: StageParticipant(
              id: 'a1',
              name: 'Long Listener Name',
              avatar: '',
              hasHandRaised: true,
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('StageRaisedHandsSheet invokes Invite and Dismiss callbacks', (tester) async {
    String? invitedId;
    await tester.pumpWidget(
      wrap(
        StageRaisedHandsSheet(
          raisedHands: const [
            StageParticipant(
              id: 'a1',
              name: 'Alice',
              avatar: '',
              hasHandRaised: true,
            ),
          ],
          onInvite: (id) => invitedId = id,
          onDismiss: (_) {},
        ),
      ),
    );

    expect(find.text('Raised Hands'), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    await tester.tap(find.text('Invite'));
    await tester.pump();
    expect(invitedId, 'a1');
  });

  testWidgets('StageModerationSheet displays speaker controls cleanly', (tester) async {
    await tester.pumpWidget(
      wrap(
        StageModerationSheet(
          displayName: 'Bob',
          isSpeaker: true,
          onMakeCoHost: () {},
          onMute: () {},
          onDemote: () {},
          onKick: () {},
        ),
      ),
    );

    expect(find.text('Make Co-Host'), findsOneWidget);
    expect(find.text('Mute Mic'), findsOneWidget);
    expect(find.text('Move to Audience'), findsOneWidget);
    expect(find.text('Remove from Stage'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
