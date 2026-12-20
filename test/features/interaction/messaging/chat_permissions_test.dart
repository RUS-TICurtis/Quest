import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/messaging/domain/chat_permissions.dart';

void main() {
  group('ChatPermission', () {
    test('default member mask includes bits 0..5 (63)', () {
      expect(ChatPermission.defaultMemberMask, 63);
      expect(ChatPermission.fullCreatorMask, 4095);
      expect(
        ChatPermission.hasPermission(
          ChatPermission.defaultMemberMask,
          ChatPermission.sendText,
        ),
        isTrue,
      );
      expect(
        ChatPermission.hasPermission(
          ChatPermission.defaultMemberMask,
          ChatPermission.pinMessages,
        ),
        isFalse,
      );
    });

    test('computes effective permissions using (default | allow) & ~deny', () {
      // Creator always gets full rights
      expect(
        ChatPermission.computeEffectivePermissions(
          defaultMemberPermissions: 0,
          role: 'creator',
          denyPermissions: ChatPermission.fullCreatorMask,
        ),
        ChatPermission.fullCreatorMask,
      );

      // Banned always gets 0
      expect(
        ChatPermission.computeEffectivePermissions(
          defaultMemberPermissions: ChatPermission.fullCreatorMask,
          role: 'banned',
          allowPermissions: ChatPermission.sendText,
        ),
        0,
      );

      // Member allowed pinMessages, denied sendMedia
      final effective = ChatPermission.computeEffectivePermissions(
        defaultMemberPermissions: ChatPermission.defaultMemberMask,
        role: 'member',
        allowPermissions: ChatPermission.pinMessages,
        denyPermissions: ChatPermission.sendMedia,
      );
      expect(
        ChatPermission.hasPermission(effective, ChatPermission.pinMessages),
        isTrue,
      );
      expect(
        ChatPermission.hasPermission(effective, ChatPermission.sendMedia),
        isFalse,
      );
      expect(
        ChatPermission.hasPermission(effective, ChatPermission.sendText),
        isTrue,
      );
    });
  });
}
