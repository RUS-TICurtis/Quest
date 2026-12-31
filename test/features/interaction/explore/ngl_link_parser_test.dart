import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/ngl_link_parser.dart';

void main() {
  group('parseQuestNglHandle', () {
    test('parses full HTTPS and scheme-less qwst.run/ngl URLs', () {
      expect(parseQuestNglHandle('https://qwst.run/ngl/alice'), 'alice');
      expect(parseQuestNglHandle('http://qwst.run/ngl/bob?ref=story'), 'bob');
      expect(parseQuestNglHandle('qwst.run/ngl/kwame'), 'kwame');
      expect(parseQuestNglHandle('https://www.qwst.run/ngl/@ama'), 'ama');
    });

    test('parses @handles and rejects invalid/unrelated input', () {
      expect(parseQuestNglHandle('@kofi'), 'kofi');
      expect(parseQuestNglHandle(''), isNull);
      expect(parseQuestNglHandle('https://example.com/ngl/alice'), isNull);
      expect(parseQuestNglHandle('just some text'), isNull);
    });
  });

  group('buildQuestNglLink', () {
    test('builds canonical link without duplicate @ prefix', () {
      expect(buildQuestNglLink('@alice'), 'https://qwst.run/ngl/alice');
      expect(buildQuestNglLink('alice'), 'https://qwst.run/ngl/alice');
    });
  });
}
