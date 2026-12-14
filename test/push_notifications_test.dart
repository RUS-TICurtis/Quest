import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/network/network_info.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/push_device_service.dart';
import 'package:quest/core/services/push_notification_processor.dart';
import 'package:quest/core/services/push_payload.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/identity/auth/data/auth_repository.dart';
import 'package:quest/features/interaction/messaging/data/chat_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

class _FakeAuthRepository implements AuthRepository {
  final List<String> callLog;
  final User? initialUser;
  final StreamController<User?> _authController =
      StreamController<User?>.broadcast();

  _FakeAuthRepository({required this.callLog, this.initialUser});

  @override
  User? get currentUser => initialUser;

  @override
  Stream<User?> get authStateChanges => _authController.stream;

  @override
  Future<void> signOut() async {
    callLog.add('repo.signOut');
  }

  @override
  Future<User?> signInWithEmail(String email, String password) async => null;

  @override
  Future<AuthResponse> signUpWithEmail(
    String email,
    String password,
    String name,
  ) =>
      throw UnimplementedError();

  @override
  Future<AuthResponse?> signInWithGoogleNative() async => null;

  @override
  Future<bool> hasCompletedProfile(String userId) async => true;

  @override
  Future<AuthResponse> signInAnonymously() => throw UnimplementedError();

  void dispose() => _authController.close();
}

User _memberUser(String id) => User(
      id: id,
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: DateTime(2026, 12, 12).toIso8601String(),
      isAnonymous: false,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PushTokenType & PushPayload parsing', () {
    test('parses Quest-native camelCase keys and resolves default routes', () {
      final msg = PushPayload.fromMap({
        'type': 'MESSAGE_NEW',
        'userId': 'u_1',
        'roomId': 'room_42',
        'senderId': 'u_2',
        'senderName': 'Alice',
        'messageId': 'msg_9',
        'messagePreview': 'See you at 5!',
      });

      expect(msg.type, PushNotificationType.messageNew);
      expect(msg.userId, 'u_1');
      expect(msg.roomId, 'room_42');
      expect(msg.senderId, 'u_2');
      expect(msg.senderName, 'Alice');
      expect(msg.messageId, 'msg_9');
      expect(msg.messagePreview, 'See you at 5!');
      expect(msg.isSilent, isFalse);
      expect(msg.resolveRoute(), '/connect/room_42');

      final call = PushPayload.fromMap({
        'type': 'PHONE_CALL_REQUEST',
        'userId': 'u_1',
        'callId': 'call_77',
        'callType': 'video',
      });
      expect(call.type, PushNotificationType.phoneCallRequest);
      expect(call.resolveRoute(), '/call/call_77');

      final announcement = PushPayload.fromMap({
        'type': 'MESSAGE_ANNOUNCEMENT',
        'announcementId': 'ann_1',
        'title': 'Town Hall',
        'body': 'Starts in 10 mins',
      });
      expect(announcement.resolveRoute(), '/notifications');
    });

    test('supports snake_case fallback keys and rejects unsafe routes', () {
      final snake = PushPayload.fromMap({
        'type': 'MESSAGE_NEW',
        'user_id': 'u_snake',
        'room_id': 'room_snake',
        'sender_id': 'u_other',
        'sender_name': 'Bob',
        'message_id': 'm_1',
        'message_preview': 'Fallback preview',
        'route': 'https://evil.example/phish',
      });

      expect(snake.userId, 'u_snake');
      expect(snake.roomId, 'room_snake');
      expect(snake.senderId, 'u_other');
      expect(snake.senderName, 'Bob');
      expect(snake.messageId, 'm_1');
      expect(snake.messagePreview, 'Fallback preview');
      // Unsafe external route is ignored and safe fallback route is resolved
      expect(snake.resolveRoute(), '/connect/room_snake');

      expect(PushPayload.isSafeAppRoute('/connect/123'), isTrue);
      expect(PushPayload.isSafeAppRoute('//evil.com'), isFalse);
      expect(PushPayload.isSafeAppRoute('https://evil.com'), isFalse);
      expect(PushPayload.isSafeAppRoute('javascript:alert(1)'), isFalse);
      expect(PushPayload.isSafeAppRoute(''), isFalse);
    });
  });

  group('PushTemplateFormatter', () {
    test('formats message, audio/video call, and announcement templates', () {
      final msg = PushPayload.fromMap({
        'type': 'MESSAGE_NEW',
        'senderName': 'Maya',
        'messagePreview': 'Heading over now',
      });
      final formattedMsg = PushTemplateFormatter.format(msg);
      expect(formattedMsg.title, 'Maya');
      expect(formattedMsg.body, 'Heading over now');

      final audioCall = PushPayload.fromMap({
        'type': 'PHONE_CALL_REQUEST',
        'senderName': 'Leo',
        'callType': 'audio',
      });
      expect(
        PushTemplateFormatter.format(audioCall),
        (title: 'Leo', body: 'Incoming voice call'),
      );

      final videoCall = PushPayload.fromMap({
        'type': 'PHONE_CALL_REQUEST',
        'senderName': 'Leo',
        'callType': 'video',
      });
      expect(
        PushTemplateFormatter.format(videoCall),
        (title: 'Leo', body: 'Incoming video call'),
      );

      final ann = PushPayload.fromMap({
        'type': 'MESSAGE_ANNOUNCEMENT',
        'title': 'Quest Update',
        'body': 'New season is live',
      });
      expect(
        PushTemplateFormatter.format(ann),
        (title: 'Quest Update', body: 'New season is live'),
      );
      expect(PushTemplateFormatter.announcementDedupKey(ann), startsWith('hash:'));
    });
  });

  group('PushNotificationProcessor', () {
    late LocalStorageService storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      storage = LocalStorageService(prefs);
    });

    test('multi-account user_id guard drops mismatched and signed-out payloads',
        () async {
      String? activeUserId = 'user_A';
      var shownCount = 0;

      final processor = PushNotificationProcessor(
        localStorage: storage,
        getCurrentUserId: () => activeUserId,
        showChatNotification: ({
          required String senderName,
          required String preview,
          String? roomId,
          String? payload,
        }) async {
          shownCount++;
        },
      );

      final payloadForB = PushPayload.fromMap({
        'type': 'MESSAGE_NEW',
        'userId': 'user_B',
        'roomId': 'r1',
        'senderName': 'Sender',
        'messagePreview': 'Secret',
      });

      expect(
        await processor.process(payloadForB),
        PushProcessOutcome.droppedUserMismatch,
      );
      expect(shownCount, 0);

      activeUserId = null;
      expect(
        await processor.process(payloadForB),
        PushProcessOutcome.droppedUserMismatch,
      );
      expect(shownCount, 0);

      activeUserId = 'user_B';
      expect(
        await processor.process(payloadForB),
        PushProcessOutcome.displayed,
      );
      expect(shownCount, 1);
    });

    test('handles silent service notifications without showing visible alerts',
        () async {
      final cancelledRooms = <String>[];
      final readRooms = <String>[];
      final deletedMessages = <(String, String?)>[];
      final mutedRooms = <(String, bool)>[];
      var sessionRevokedCalls = 0;
      var visibleCount = 0;

      final processor = PushNotificationProcessor(
        localStorage: storage,
        getCurrentUserId: () => 'user_1',
        showChatNotification: ({
          required String senderName,
          required String preview,
          String? roomId,
          String? payload,
        }) async {
          visibleCount++;
        },
        showGeneralNotification: ({
          required String title,
          required String body,
          String? payload,
        }) async {
          visibleCount++;
        },
        cancelChatNotification: (roomId) async => cancelledRooms.add(roomId),
        markRoomReadLocally: (roomId) async => readRooms.add(roomId),
        deleteMessageLocally: (roomId, msgId) async =>
            deletedMessages.add((roomId, msgId)),
        setThreadMutedLocally: (roomId, muted) async {
          mutedRooms.add((roomId, muted));
          await storage.setThreadMuted(roomId, muted);
        },
        onSessionRevoked: () async => sessionRevokedCalls++,
      );

      expect(
        await processor.process(PushPayload.fromMap({
          'type': 'READ_HISTORY',
          'userId': 'user_1',
          'roomId': 'room_read',
        })),
        PushProcessOutcome.handledSilent,
      );
      expect(cancelledRooms, ['room_read']);
      expect(readRooms, ['room_read']);

      expect(
        await processor.process(PushPayload.fromMap({
          'type': 'MESSAGE_DELETED',
          'userId': 'user_1',
          'roomId': 'room_del',
          'messageId': 'msg_88',
        })),
        PushProcessOutcome.handledSilent,
      );
      expect(cancelledRooms, ['room_read', 'room_del']);
      expect(deletedMessages, [('room_del', 'msg_88')]);

      expect(
        await processor.process(PushPayload.fromMap({
          'type': 'MESSAGE_MUTED',
          'userId': 'user_1',
          'roomId': 'room_mute',
        })),
        PushProcessOutcome.handledSilent,
      );
      expect(mutedRooms, [('room_mute', true)]);
      expect(storage.getMutedThreadIds(), contains('room_mute'));

      expect(
        await processor.process(PushPayload.fromMap({
          'type': 'SESSION_REVOKE',
          'userId': 'user_1',
        })),
        PushProcessOutcome.handledSilent,
      );
      expect(sessionRevokedCalls, 1);
      expect(visibleCount, 0);
    });

    test('deduplicates MESSAGE_ANNOUNCEMENT for 7 days and allows after pruning',
        () async {
      var generalCount = 0;
      final processor = PushNotificationProcessor(
        localStorage: storage,
        getCurrentUserId: () => 'user_1',
        showGeneralNotification: ({
          required String title,
          required String body,
          String? payload,
        }) async {
          generalCount++;
        },
      );

      final t0 = DateTime.utc(2026, 12, 1, 12, 0);
      final ann = PushPayload.fromMap({
        'type': 'MESSAGE_ANNOUNCEMENT',
        'announcementId': 'ann_900',
        'title': 'Maintenance',
        'body': 'Tonight at 02:00 UTC',
      });

      expect(
        await processor.process(ann, now: t0),
        PushProcessOutcome.displayed,
      );
      expect(generalCount, 1);
      expect(storage.hasSeenAnnouncement('ann_900', now: t0), isTrue);

      // Duplicate 6 days later is dropped
      final day6 = t0.add(const Duration(days: 6));
      expect(
        await processor.process(ann, now: day6),
        PushProcessOutcome.droppedDuplicateAnnouncement,
      );
      expect(generalCount, 1);

      // After 7 days, entry expires, prunes cleanly, and allows re-display
      final day7Plus = t0.add(const Duration(days: 7, minutes: 1));
      expect(storage.hasSeenAnnouncement('ann_900', now: day7Plus), isFalse);
      expect(await storage.pruneSeenAnnouncements(now: day7Plus), 1);
      expect(
        await processor.process(ann, now: day7Plus),
        PushProcessOutcome.displayed,
      );
      expect(generalCount, 2);
    });
  });

  group('LocalStorageService push keys & clearProfile', () {
    test('saves, removes, and clears push registration keys on clearProfile',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LocalStorageService(prefs);

      await storage.setString('unrelated_key', 'keep_me');
      await storage.savePushRegistrationState(
        userId: 'u_10',
        tokenType: 'fcm',
        token: 'tok_abc',
        now: DateTime.utc(2026, 12, 12, 10, 0),
      );

      final saved = storage.getPushRegistrationState();
      expect(saved.userId, 'u_10');
      expect(saved.tokenType, 'fcm');
      expect(saved.token, 'tok_abc');
      expect(saved.registeredAtMs, isNotNull);

      await storage.clearProfile();
      final afterClear = storage.getPushRegistrationState();
      expect(afterClear.userId, isNull);
      expect(afterClear.tokenType, isNull);
      expect(afterClear.token, isNull);
      expect(afterClear.registeredAtMs, isNull);

      expect(storage.getString('unrelated_key'), 'keep_me');
      await storage.remove('unrelated_key');
      expect(storage.getString('unrelated_key'), isNull);
    });
  });

  group('PushDeviceService guarded init, 24h throttle & sign-out unreg', () {
    late LocalStorageService storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      storage = LocalStorageService(prefs);
    });

    test('guarded Firebase init never throws on unsupported or unconfigured hosts',
        () async {
      expect(
        await PushDeviceService.ensureFirebaseInitialized(
          platformSupportedOverride: false,
        ),
        isFalse,
      );
      expect(
        await PushDeviceService.ensureFirebaseInitialized(
          platformSupportedOverride: true,
          initializer: () async => throw StateError('Missing google-services.json'),
        ),
        isFalse,
      );
    });

    test('enforces 24h throttle and bypasses on >24h, token change, or user change',
        () async {
      final rpcCalls = <(String, Map<String, dynamic>)>[];
      var currentToken = 'fcm_token_1';
      final t0 = DateTime.utc(2026, 12, 12, 9, 0);

      final service = PushDeviceService(
        localStorage: storage,
        ensureFirebaseOverride: () async => true,
        getTokenOverride: () async => currentToken,
        tokenTypeOverride: () => PushTokenType.fcm,
        deviceModelOverride: () => 'Pixel 9',
        appVersionOverride: () => '1.0.0+1',
        callRpc: (fn, params) async => rpcCalls.add((fn, params)),
      );

      // Guest users are never registered
      expect(
        await service.registerDeviceIfNeeded(
          userId: 'guest_1',
          isGuest: true,
          now: t0,
        ),
        isFalse,
      );
      expect(rpcCalls, isEmpty);

      // First registration executes RPC
      expect(
        await service.registerDeviceIfNeeded(userId: 'u_1', now: t0),
        isTrue,
      );
      expect(rpcCalls.length, 1);
      expect(rpcCalls.first.$1, 'register_push_device');
      expect(rpcCalls.first.$2, {
        'p_token_type': 'fcm',
        'p_token': 'fcm_token_1',
        'p_device_model': 'Pixel 9',
        'p_app_version': '1.0.0+1',
      });

      // Within 24h for same user + token -> skipped
      expect(
        await service.registerDeviceIfNeeded(
          userId: 'u_1',
          now: t0.add(const Duration(hours: 23)),
        ),
        isFalse,
      );
      expect(rpcCalls.length, 1);

      // After 24h -> re-registers
      final t25 = t0.add(const Duration(hours: 25));
      expect(
        await service.registerDeviceIfNeeded(userId: 'u_1', now: t25),
        isTrue,
      );
      expect(rpcCalls.length, 2);

      // Token change within 24h -> bypasses throttle
      currentToken = 'fcm_token_2';
      expect(
        await service.registerDeviceIfNeeded(
          userId: 'u_1',
          now: t25.add(const Duration(minutes: 5)),
        ),
        isTrue,
      );
      expect(rpcCalls.length, 3);

      // User switch within 24h -> bypasses throttle
      expect(
        await service.registerDeviceIfNeeded(
          userId: 'u_2',
          now: t25.add(const Duration(minutes: 10)),
        ),
        isTrue,
      );
      expect(rpcCalls.length, 4);

      // Unregister calls unregister_push_device and clears throttle cache
      expect(await service.unregisterCurrentDevice(), isTrue);
      expect(rpcCalls.last.$1, 'unregister_push_device');
      expect(rpcCalls.last.$2, {
        'p_token_type': 'fcm',
        'p_token': 'fcm_token_2',
      });
      expect(storage.getPushRegistrationState().token, isNull);

      service.dispose();
    });

    test('AuthNotifier.signOut unregisters push device BEFORE repository signOut',
        () async {
      final callLog = <String>[];
      await storage.savePushRegistrationState(
        userId: 'u_order',
        tokenType: 'fcm',
        token: 'tok_order',
      );

      final fakeRepo = _FakeAuthRepository(
        callLog: callLog,
        initialUser: _memberUser('u_order'),
      );
      final pushService = PushDeviceService(
        localStorage: storage,
        ensureFirebaseOverride: () async => true,
        getTokenOverride: () async => 'tok_order',
        callRpc: (fn, params) async => callLog.add('rpc.$fn'),
      );

      final container = ProviderContainer(
        overrides: [
          localStorageServiceProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(fakeRepo),
          pushDeviceServiceProvider.overrideWithValue(pushService),
        ],
      );
      addTearDown(() {
        fakeRepo.dispose();
        container.dispose();
      });

      await container.read(authProvider.notifier).signOut();

      expect(callLog, ['rpc.unregister_push_device', 'repo.signOut']);
      expect(container.read(authProvider).user, isNull);
    });
  });

  group('AppNotificationService tap stream & payload normalization', () {
    test('normalizes routes, JSON payloads, and legacy bare roomIds', () {
      expect(
        AppNotificationService.normalizeTapPayload('/connect/r1'),
        '/connect/r1',
      );
      expect(
        AppNotificationService.normalizeTapPayload('/call/c1'),
        '/call/c1',
      );
      expect(
        AppNotificationService.normalizeTapPayload('/notifications'),
        '/notifications',
      );
      expect(
        AppNotificationService.normalizeTapPayload(
          '{"type":"PHONE_CALL_REQUEST","callId":"call_99"}',
        ),
        '/call/call_99',
      );
      expect(
        AppNotificationService.normalizeTapPayload('legacy_room_7'),
        '/connect/legacy_room_7',
      );
      expect(
        AppNotificationService.normalizeTapPayload('https://evil.com'),
        isNull,
      );
    });

    test('handleNotificationResponse emits normalized routes on notificationTapStream',
        () async {
      final service = AppNotificationService();
      final emitted = <String>[];
      final sub = service.notificationTapStream.listen(emitted.add);
      addTearDown(sub.cancel);

      service.handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: '/connect/room_abc',
        ),
      );
      service.handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: 'legacy_room_2',
        ),
      );

      await Future<void>.delayed(Duration.zero);
      expect(emitted, ['/connect/room_abc', '/connect/legacy_room_2']);
    });
  });

  group('SupabaseChatRepository.toggleMuteThread sync & offline fallback', () {
    late LocalStorageService storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      storage = LocalStorageService(prefs);
    });

    test('syncs chat_participants.is_muted remotely and falls back gracefully offline',
        () async {
      final remoteCalls = <(String, String, bool)>[];
      var shouldThrow = false;

      final repo = SupabaseChatRepository(
        SupabaseClient(
          'http://127.0.0.1:54321',
          'test-anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
        NetworkInfo(Connectivity()),
        LocalDatabaseService(),
        storage,
        currentUserIdOverride: () => 'user_sync_1',
        remoteMuteSyncOverride: (roomId, userId, isMuted) async {
          if (shouldThrow) {
            throw Exception('Network unreachable');
          }
          remoteCalls.add((roomId, userId, isMuted));
        },
      );
      addTearDown(repo.dispose);

      // Online mute -> local + remote synced
      await repo.toggleMuteThread('room_55');
      expect(storage.getMutedThreadIds(), contains('room_55'));
      expect(remoteCalls, [('room_55', 'user_sync_1', true)]);

      // Offline unmute -> local updated, remote error swallowed cleanly
      shouldThrow = true;
      await repo.toggleMuteThread('room_55');
      expect(storage.getMutedThreadIds(), isNot(contains('room_55')));
      expect(remoteCalls.length, 1);

      // ai_coach never hits remote chat_participants
      shouldThrow = false;
      await repo.toggleMuteThread('ai_coach');
      expect(storage.getMutedThreadIds(), contains('ai_coach'));
      expect(remoteCalls.length, 1);
    });
  });
}
