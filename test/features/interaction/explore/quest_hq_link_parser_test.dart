import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_hq_link_parser.dart';

void main() {
  group('parseQuestHqLink', () {
    test('parses qwst.run/quests URLs with query parameters', () {
      final parsed = parseQuestHqLink(
        'https://qwst.run/quests?q=Take+a+walk&to=@ama&threadId=t_9&tab=assign',
      );
      expect(parsed, isNotNull);
      expect(parsed!.questText, 'Take a walk');
      expect(parsed.recipientHandle, 'ama');
      expect(parsed.threadId, 't_9');
      expect(parsed.tab, 'assign');
    });

    test('parses scheme-less links and rejects unrelated hosts', () {
      final parsed = parseQuestHqLink('qwst.run/quest-hq?q=Read+10+pages');
      expect(parsed?.questText, 'Read 10 pages');
      expect(parseQuestHqLink('https://example.com/quests?q=hi'), isNull);
      expect(parseQuestHqLink('https://qwst.run/quests'), isNull);
    });
  });

  group('buildQuestHqLink & stableQuestKey', () {
    test('builds canonical link and deterministic FNV-1a key', () {
      expect(
        buildQuestHqLink(questText: 'Stretch 3 min', recipientHandle: '@kojo'),
        'https://qwst.run/quests?q=Stretch+3+min&to=kojo',
      );
      final k1 = stableQuestKey('thread_1', '🎯 Friend quest: Walk');
      final k2 = stableQuestKey('thread_1', '🎯 Friend quest: Walk');
      final k3 = stableQuestKey('thread_1', '🎯 Friend quest: Run');
      expect(k1, equals(k2));
      expect(k1, isNot(equals(k3)));
      expect(k1, startsWith('friend_quest_done_thread_1_'));
    });
  });
}
