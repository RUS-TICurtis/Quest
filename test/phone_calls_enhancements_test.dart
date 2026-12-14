import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/calls/data/call_crypto_service.dart';
import 'package:quest/features/interaction/calls/data/call_debug_collector.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';

void main() {
  group('CallCryptoService E2E DH & Emoji Fingerprints', () {
    const crypto = CallCryptoService();

    test('caller and callee derive identical shared key, Agora material, and 4 emojis', () {
      final callerPair = crypto.generateKeyPair(random: Random(101));
      final calleePair = crypto.generateKeyPair(random: Random(202));

      expect(crypto.verifyGAHash(callerPair.publicBytes256, callerPair.gAHashHex), isTrue);
      expect(crypto.verifyGAHash(calleePair.publicBytes256, callerPair.gAHashHex), isFalse);

      final callerMaterial = crypto.deriveCallMaterial(
        privateExponent: callerPair.privateExponent,
        peerPublicBytes: calleePair.publicBytes256,
        gABytes: callerPair.publicBytes256,
        callId: 'call-123',
      );
      final calleeMaterial = crypto.deriveCallMaterial(
        privateExponent: calleePair.privateExponent,
        peerPublicBytes: callerPair.publicBytes256,
        gABytes: callerPair.publicBytes256,
        callId: 'call-123',
      );

      expect(callerMaterial.sharedKeyBytes, equals(calleeMaterial.sharedKeyBytes));
      expect(callerMaterial.keyFingerprint, equals(calleeMaterial.keyFingerprint));
      expect(callerMaterial.emojiFingerprint.length, 4);
      expect(callerMaterial.emojiFingerprint, equals(calleeMaterial.emojiFingerprint));
      expect(callerMaterial.agoraEncryptionKey, equals(calleeMaterial.agoraEncryptionKey));
      expect(callerMaterial.agoraEncryptionSalt, equals(calleeMaterial.agoraEncryptionSalt));
    });
  });

  group('CallModels lifecycle, discard reasons, signals & ratings', () {
    test('CallDiscardReason round-trips all Telegram discard reasons', () {
      for (final reason in CallDiscardReason.values) {
        expect(CallDiscardReason.fromString(reason.value), equals(reason));
      }
      expect(CallDiscardReason.fromString('unknown'), isNull);
    });

    test('CallRatingProblemTag includes expected problem tags & hashtags', () {
      expect(CallRatingProblemTag.allTags, containsAll([
        'echo',
        'noise',
        'interruptions',
        'distorted_speech',
        'silent_local',
        'silent_remote',
        'dropped',
        'distorted_video',
        'pixelated_video',
      ]));
      expect(CallRatingProblemTag.hashtagFor(CallRatingProblemTag.echo), '#echo');
    });

    test('CallSignal and CallRating serialize/deserialize cleanly', () {
      final signal = CallSignal.fromJson({
        'id': 'sig-1',
        'call_id': 'call-1',
        'sender_id': 'user-a',
        'payload': base64Encode([1, 2, 3]),
        'created_at': '2026-12-12T15:00:00Z',
      });
      expect(signal.toJson()['call_id'], 'call-1');

      final rating = CallRating.fromJson({
        'id': 'rat-1',
        'call_id': 'call-1',
        'rater_id': 'user-a',
        'rating': 4,
        'problem_tags': ['echo', 'noise'],
        'comment': 'Slight echo #echo #noise',
        'user_initiative': false,
      });
      expect(rating.rating, 4);
      expect(rating.problemTags, ['echo', 'noise']);
    });
  });

  group('CallDebugCollector redaction', () {
    test('redacts sensitive secrets, tokens, and private keys from debug output', () {
      final collector = CallDebugCollector(
        callId: 'call-99',
        role: 'caller',
        callType: CallType.video,
        protocol: CallProtocol.defaultQuest(),
      );
      collector.markReceivedAck();
      collector.markAnswered();
      collector.recordEvent('dh_completed', {
        'key_fingerprint': 'abc123',
        'shared_key': 'SUPER_SECRET_KEY',
        'rtc_token': 'eyJhbGciOiJIUzI1NiJ9.payload.sig',
      });
      collector.markDiscarded(
        status: CallStatus.ended,
        reason: CallDiscardReason.hangup,
        durationSeconds: 42,
      );

      final jsonStr = jsonEncode(collector.toRedactedJson());
      expect(jsonStr, contains('abc123'));
      expect(jsonStr, isNot(contains('SUPER_SECRET_KEY')));
      expect(jsonStr, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
    });
  });
}
