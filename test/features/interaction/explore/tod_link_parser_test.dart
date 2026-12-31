import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/tod_link_parser.dart';

void main() {
  group('parseTruthOrDareLink', () {
    test('parses short /tod/<sessionId> URLs with optional query params', () {
      final parsed = parseTruthOrDareLink(
        'https://qwst.run/tod/sess_42?inviteId=inv_9&peer=Ama',
      );
      expect(parsed, isNotNull);
      expect(parsed!.sessionId, 'sess_42');
      expect(parsed.inviteId, 'inv_9');
      expect(parsed.peerName, 'Ama');
    });

    test('parses scheme-less and legacy /games/truth-or-dare URLs', () {
      final shortLink = parseTruthOrDareLink('qwst.run/tod/abc123');
      expect(shortLink?.sessionId, 'abc123');

      final legacy = parseTruthOrDareLink(
        'https://qwst.run/explore/games/truth-or-dare?session=s_7&peerUid=u_2',
      );
      expect(legacy?.sessionId, 's_7');
      expect(legacy?.peerUid, 'u_2');
    });

    test('rejects unrelated domains or missing session IDs', () {
      expect(parseTruthOrDareLink(''), isNull);
      expect(parseTruthOrDareLink('https://example.com/tod/123'), isNull);
      expect(parseTruthOrDareLink('https://qwst.run/tod'), isNull);
    });
  });

  group('buildTruthOrDareLink', () {
    test('builds base or session links cleanly', () {
      expect(buildTruthOrDareLink(), 'https://qwst.run/tod');
      expect(
        buildTruthOrDareLink(sessionId: 's_1', inviteId: 'i_2', peerName: 'Kojo'),
        'https://qwst.run/tod/s_1?inviteId=i_2&peer=Kojo',
      );
    });
  });
}
