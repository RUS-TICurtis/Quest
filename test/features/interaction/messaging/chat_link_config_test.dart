import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';

void main() {
  group('ChatLinkConfig', () {
    test('uses q.runners/ for containers and q.runner/ for profiles', () {
      expect(ChatLinkConfig.containerDomainPrefix, 'q.runners/');
      expect(ChatLinkConfig.profileDomainPrefix, 'q.runner/');
      expect(
        ChatLinkConfig.containerLink('Accra_Devs'),
        'q.runners/accra_devs',
      );
      expect(
        ChatLinkConfig.profileLink('@Curtis'),
        'q.runner/curtis',
      );
      expect(
        ChatLinkConfig.inviteLink('AbCd123'),
        'q.runners/+AbCd123',
      );
      expect(
        ChatLinkConfig.inviteLink('+AlreadyPlus'),
        'q.runners/+AlreadyPlus',
      );
    });

    test('validates handles strictly between 5 and 32 word characters', () {
      expect(ChatLinkConfig.isValidHandle('abc'), isFalse);
      expect(ChatLinkConfig.isValidHandle('abcd'), isFalse);
      expect(ChatLinkConfig.isValidHandle('abcde'), isTrue);
      expect(ChatLinkConfig.isValidHandle('quest_runners_2026'), isTrue);
      expect(ChatLinkConfig.isValidHandle('bad-handle!'), isFalse);
      expect(ChatLinkConfig.isValidHandle('a' * 33), isFalse);
      expect(ChatLinkConfig.isValidHandle('@valid_handle'), isTrue);
    });

    test('slugifies names and generates valid editable handle suggestions', () {
      expect(ChatLinkConfig.slugifyHandle('Accra Devs! #2026'), 'accra_devs_2026');
      expect(ChatLinkConfig.slugifyHandle('  Hi  '), 'hi');
      final suggestions = ChatLinkConfig.suggestHandles('Accra Devs');
      expect(suggestions, isNotEmpty);
      for (final s in suggestions) {
        expect(ChatLinkConfig.isValidHandle(s), isTrue);
      }
      final shortSuggestions = ChatLinkConfig.suggestHandles('Hi');
      expect(shortSuggestions, isNotEmpty);
      for (final s in shortSuggestions) {
        expect(ChatLinkConfig.isValidHandle(s), isTrue);
      }
    });
  });
}
