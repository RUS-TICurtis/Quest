import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/stories/data/story_draft_payload.dart';

void main() {
  group('StoryDraftPayload.containsPotentialPersonalInfo', () {
    test('detects handles, emails, and phone numbers', () {
      expect(
        StoryDraftPayload.containsPotentialPersonalInfo('Ask @alice about it'),
        isTrue,
      );
      expect(
        StoryDraftPayload.containsPotentialPersonalInfo('Mail me at test@example.com'),
        isTrue,
      );
      expect(
        StoryDraftPayload.containsPotentialPersonalInfo('Call +233 55 123 4567'),
        isTrue,
      );
    });

    test('returns false for ordinary anonymous questions', () {
      expect(
        StoryDraftPayload.containsPotentialPersonalInfo('What song is on repeat?'),
        isFalse,
      );
      expect(StoryDraftPayload.containsPotentialPersonalInfo(''), isFalse);
    });
  });
}
