import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/services/share/app_share_bridge.dart';
import 'package:quest/core/services/share/inbound_share_controller.dart';

void main() {
  group('InboundSharePayload.fromMap', () {
    test('parses chat target, Direct Share ID, text, and files', () {
      final payload = InboundSharePayload.fromMap({
        'target': 'chat',
        'shortcutId': 'room-42',
        'text': 'Check this out',
        'subject': 'Quest Clip',
        'files': [
          {
            'path': '/cache/shared_inbound/a.jpg',
            'name': 'a.jpg',
            'mimeType': 'image/jpeg',
            'sizeBytes': 1024,
          },
          {
            'path': '/cache/shared_inbound/b.mp4',
            'name': 'b.mp4',
            'mimeType': 'video/mp4',
            'sizeBytes': 4096,
          },
        ],
        'skippedCount': 0,
        'skippedOversizeCount': 0,
      });

      expect(payload.target, ShareDestination.chat);
      expect(payload.directChatId, 'room-42');
      expect(payload.text, 'Check this out');
      expect(payload.subject, 'Quest Clip');
      expect(payload.files.length, 2);
      expect(payload.files.first.isImage, isTrue);
      expect(payload.files.last.isVideo, isTrue);
      expect(payload.isEmpty, isFalse);
      expect(payload.hasSkippedFiles, isFalse);
    });

    test('maps story, post, and unknown targets safely', () {
      final story = InboundSharePayload.fromMap({'target': 'story'});
      final post = InboundSharePayload.fromMap({'target': 'post'});
      final fallback = InboundSharePayload.fromMap({'target': 'unknown'});

      expect(story.target, ShareDestination.story);
      expect(post.target, ShareDestination.post);
      expect(fallback.target, ShareDestination.chat);
    });

    test('tracks oversize and count-capped skipped files', () {
      final payload = InboundSharePayload.fromMap({
        'target': 'chat',
        'files': const [],
        'skippedCount': 2,
        'skippedOversizeCount': 1,
      });

      expect(payload.isEmpty, isTrue);
      expect(payload.hasSkippedFiles, isTrue);
      expect(payload.skippedCount, 2);
      expect(payload.skippedOversizeCount, 1);
    });
  });

  group('InboundShareNotifier lifecycle', () {
    test('defers payload for guest/auth and resumes after login', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const payload = InboundSharePayload(
        target: ShareDestination.post,
        text: 'Shared link https://qwst.run/experience/1',
      );

      final notifier = container.read(inboundShareProvider.notifier);
      notifier.receivePayload(payload);
      expect(container.read(inboundShareProvider).activePayload, payload);

      notifier.deferForAuth(payload);
      expect(container.read(inboundShareProvider).activePayload, isNull);
      expect(container.read(inboundShareProvider).deferredForAuth, payload);

      notifier.resumeDeferredAfterLogin();
      expect(container.read(inboundShareProvider).activePayload, payload);
      expect(container.read(inboundShareProvider).deferredForAuth, isNull);
    });

    test('handleLogout clears active and deferred payloads', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const payload = InboundSharePayload(
        target: ShareDestination.chat,
        text: 'Hello',
      );

      final notifier = container.read(inboundShareProvider.notifier);
      notifier.deferForAuth(payload);
      await notifier.handleLogout();

      final state = container.read(inboundShareProvider);
      expect(state.activePayload, isNull);
      expect(state.deferredForAuth, isNull);
    });
  });
}
