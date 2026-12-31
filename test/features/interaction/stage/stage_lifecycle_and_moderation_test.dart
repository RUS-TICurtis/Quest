import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/stage/data/stage_models.dart';

void main() {
  group('Stage models & role authorization', () {
    test('StageRole maps DB values accurately and enforces speak/moderate flags', () {
      expect(StageRole.fromDb('host'), StageRole.host);
      expect(StageRole.fromDb('co_host'), StageRole.coHost);
      expect(StageRole.fromDb('speaker'), StageRole.speaker);
      expect(StageRole.fromDb('listener'), StageRole.listener);
      expect(StageRole.fromDb('unknown'), StageRole.listener);

      expect(StageRole.host.canSpeak, isTrue);
      expect(StageRole.coHost.canSpeak, isTrue);
      expect(StageRole.speaker.canSpeak, isTrue);
      expect(StageRole.listener.canSpeak, isFalse);

      expect(StageRole.host.canModerate, isTrue);
      expect(StageRole.coHost.canModerate, isTrue);
      expect(StageRole.speaker.canModerate, isFalse);
      expect(StageRole.listener.canModerate, isFalse);
    });

    test('StageRoomKind maps DB values accurately', () {
      expect(StageRoomKind.fromDb('stage'), StageRoomKind.stage);
      expect(StageRoomKind.fromDb('group_call'), StageRoomKind.groupCall);
      expect(
        StageRoomKind.fromDb('community_voice'),
        StageRoomKind.communityVoice,
      );
      expect(StageRoomKind.fromDb(null), StageRoomKind.stage);
    });

    test('StageState computes raisedHands, participantCount, and canLocalSpeak', () {
      final state = StageState(
        stageId: 'stage-1',
        title: 'Test Stage',
        topic: 'Topic',
        communityName: 'Builders',
        kind: StageRoomKind.stage,
        localRole: StageRole.listener,
        speakers: const [
          StageSpeaker(
            id: 'h1',
            name: 'Host',
            role: 'Host',
            stageRole: StageRole.host,
            avatar: '',
            isSpeaking: true,
          ),
        ],
        audience: const [
          StageParticipant(id: 'a1', name: 'Alice', avatar: '', hasHandRaised: true),
          StageParticipant(id: 'a2', name: 'Bob', avatar: ''),
        ],
      );

      expect(state.participantCount, 3);
      expect(state.raisedHands.length, 1);
      expect(state.raisedHands.first.id, 'a1');
      expect(state.canLocalSpeak, isFalse);
      expect(state.hasActiveSpeaker, isTrue);

      final groupState = state.copyWith(kind: StageRoomKind.groupCall);
      expect(groupState.canLocalSpeak, isTrue);

      final voiceState = state.copyWith(kind: StageRoomKind.communityVoice);
      expect(voiceState.canLocalSpeak, isTrue);
    });
  });
}
