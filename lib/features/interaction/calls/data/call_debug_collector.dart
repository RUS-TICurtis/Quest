import 'dart:collection';

import 'package:quest/features/interaction/calls/data/call_models.dart';

class CallDebugEvent {
  final DateTime timestamp;
  final String type;
  final Map<String, dynamic> detail;

  const CallDebugEvent({
    required this.timestamp,
    required this.type,
    this.detail = const {},
  });

  Map<String, dynamic> toJson() {
    return {
      'ts': timestamp.toUtc().toIso8601String(),
      'type': type,
      if (detail.isNotEmpty) 'detail': detail,
    };
  }
}

class CallDebugCollector {
  static const int maxEvents = 200;

  static const Set<String> _allowlistedKeys = {
    'has_g_a',
    'has_g_b',
    'has_g_a_hash',
    'key_fingerprint',
    'g_a_bytes',
    'g_b_bytes',
    'agora_encryption_enabled',
    'encryption_mode',
    'encryption_error_count',
    'emoji_count',
    'is_e2e_verified',
    'byte_length',
  };

  static const Set<String> _exactSensitiveKeys = {
    'a',
    'b',
    'key',
    'shared_key',
    'sharedkey',
    'private_exponent',
    'privateexponent',
    'g_a',
    'g_b',
    'ga',
    'gb',
    'agora_encryption_key',
    'agoraencryptionkey',
    'agora_encryption_salt',
    'agoraencryptionsalt',
    'encryption_key',
    'encryptionkey',
    'encryption_kdf_salt',
    'encryptionkdfsalt',
    'rtc_token',
    'rtctoken',
    'token',
    'jwt',
    'secret',
    'password',
    'authorization',
    'bearer',
  };

  static final List<String> _sensitiveKeyFragments = [
    'private',
    'secret',
    'shared_key',
    'sharedkey',
    'exponent',
    'token',
    'authorization',
    'bearer',
    'password',
    'salt',
    'encryption_key',
    'encryptionkey',
    'encryption_kdf',
    'encryptionkdf',
    'jwt',
  ];

  static final RegExp _bearerRegex = RegExp(
    r'Bearer\s+[A-Za-z0-9\-_\.=]+',
    caseSensitive: false,
  );
  static final RegExp _jwtRegex = RegExp(
    r'eyJ[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+',
  );
  static final RegExp _kvSecretRegex = RegExp(
    r'\b(token|secret|password|authorization|key)\s*[:=]\s*[^\s,&;]+',
    caseSensitive: false,
  );
  static final RegExp _longHexBlobRegex = RegExp(r'\b[0-9a-fA-F]{128,}\b');

  final String callId;
  final String role;
  final CallType callType;
  final CallProtocol? protocol;
  final DateTime Function() _clock;
  final Queue<CallDebugEvent> _events = Queue<CallDebugEvent>();

  final DateTime initiatedAt;
  DateTime? receivedAt;
  DateTime? answeredAt;
  DateTime? endedAt;
  int durationSeconds = 0;
  CallStatus finalStatus = CallStatus.ringing;
  CallDiscardReason? discardReason;

  String dhStage = 'none';
  bool agoraEncryptionEnabled = false;
  String encryptionMode = 'none';
  String? keyFingerprint;
  int emojiCount = 0;
  bool isE2eVerified = false;

  int? localUidAssigned;
  int? remoteUidJoined;
  int reconnectCount = 0;
  int connectionLostCount = 0;
  int encryptionErrorCount = 0;
  int? lastErrorCode;
  String? lastErrorMessage;

  CallDebugCollector({
    required this.callId,
    required this.role,
    required this.callType,
    this.protocol,
    DateTime Function()? clock,
  })  : _clock = clock ?? DateTime.now,
        initiatedAt = (clock ?? DateTime.now)();

  List<CallDebugEvent> get events => List<CallDebugEvent>.unmodifiable(_events);

  void recordEvent(String type, [Map<String, dynamic>? detail]) {
    if (_events.length >= maxEvents) {
      _events.removeFirst();
    }
    final sanitizedDetail =
        detail == null ? const <String, dynamic>{} : sanitizeMap(detail);
    _events.addLast(
      CallDebugEvent(
        timestamp: _clock(),
        type: sanitizeString(type),
        detail: sanitizedDetail,
      ),
    );
  }

  void markReceivedAck([DateTime? at]) {
    receivedAt ??= at ?? _clock();
    recordEvent('received_ack');
  }

  void markAnswered([DateTime? at]) {
    answeredAt ??= at ?? _clock();
    finalStatus = CallStatus.accepted;
    recordEvent('accepted');
  }

  void markDiscarded({
    required CallStatus status,
    CallDiscardReason? reason,
    int durationSeconds = 0,
    DateTime? at,
  }) {
    finalStatus = status;
    discardReason = reason;
    this.durationSeconds = durationSeconds < 0 ? 0 : durationSeconds;
    endedAt ??= at ?? _clock();
    recordEvent('discarded', {
      'status': status.name,
      if (reason != null) 'discard_reason': reason.value,
      'duration_seconds': this.durationSeconds,
    });
  }

  void updateE2eState({
    String? dhStage,
    bool? agoraEncryptionEnabled,
    String? encryptionMode,
    String? keyFingerprint,
    int? emojiCount,
    bool? isE2eVerified,
  }) {
    if (dhStage != null) this.dhStage = dhStage;
    if (agoraEncryptionEnabled != null) {
      this.agoraEncryptionEnabled = agoraEncryptionEnabled;
    }
    if (encryptionMode != null) this.encryptionMode = encryptionMode;
    if (keyFingerprint != null) this.keyFingerprint = keyFingerprint;
    if (emojiCount != null) this.emojiCount = emojiCount;
    if (isE2eVerified != null) this.isE2eVerified = isE2eVerified;
  }

  void markRtcLocalJoined(int uid) {
    localUidAssigned = uid;
    recordEvent('rtc_local_joined', {'uid': uid});
  }

  void markRtcRemoteJoined(int uid) {
    remoteUidJoined = uid;
    recordEvent('rtc_remote_joined', {'uid': uid});
  }

  void incrementReconnect() {
    reconnectCount++;
    recordEvent('rtc_rejoined', {'reconnect_count': reconnectCount});
  }

  void incrementConnectionLost() {
    connectionLostCount++;
    recordEvent(
      'rtc_connection_lost',
      {'connection_lost_count': connectionLostCount},
    );
  }

  void incrementEncryptionError({int? errorCode}) {
    encryptionErrorCount++;
    if (errorCode != null) {
      lastErrorCode = errorCode;
    }
    recordEvent('rtc_encryption_error', {
      'encryption_error_count': encryptionErrorCount,
      'error_code': ?errorCode,
    });
  }

  void recordError(String message, {int? code}) {
    lastErrorCode = code;
    lastErrorMessage = sanitizeString(message);
    recordEvent('error', {
      'code': ?code,
      'message': lastErrorMessage,
    });
  }

  static bool isSensitiveKey(String rawKey) {
    final normalized = rawKey.trim().toLowerCase();
    if (_allowlistedKeys.contains(normalized)) {
      return false;
    }
    if (_exactSensitiveKeys.contains(normalized)) {
      return true;
    }
    for (final fragment in _sensitiveKeyFragments) {
      if (normalized.contains(fragment)) {
        return true;
      }
    }
    return false;
  }

  static Map<String, dynamic> sanitizeMap(Map<String, dynamic> input) {
    final sanitized = <String, dynamic>{};
    for (final entry in input.entries) {
      if (isSensitiveKey(entry.key)) {
        continue;
      }
      sanitized[entry.key] = _sanitizeValue(entry.value);
    }
    return sanitized;
  }

  static dynamic _sanitizeValue(dynamic value) {
    if (value is String) {
      return sanitizeString(value);
    }
    if (value is Map<String, dynamic>) {
      return sanitizeMap(value);
    }
    if (value is Map) {
      return sanitizeMap(Map<String, dynamic>.from(value));
    }
    if (value is List) {
      return value.map(_sanitizeValue).toList();
    }
    return value;
  }

  static String sanitizeString(String input) {
    var out = input;
    out = out.replaceAll(_bearerRegex, 'Bearer [REDACTED]');
    out = out.replaceAll(_jwtRegex, '[REDACTED_JWT]');
    out = out.replaceAllMapped(
      _kvSecretRegex,
      (m) => '${m.group(1)}=[REDACTED]',
    );
    out = out.replaceAll(_longHexBlobRegex, '[REDACTED_HEX]');
    return out;
  }

  Map<String, dynamic> toRedactedJson() {
    return {
      'schema_version': 1,
      'call_id': callId,
      'role': role,
      'call_type': callType.name,
      if (protocol != null) 'protocol': protocol!.toJson(),
      'lifecycle': {
        'initiated_at': initiatedAt.toUtc().toIso8601String(),
        'received_at': receivedAt?.toUtc().toIso8601String(),
        'answered_at': answeredAt?.toUtc().toIso8601String(),
        'ended_at': endedAt?.toUtc().toIso8601String(),
        'duration_seconds': durationSeconds,
        'final_status': finalStatus.name,
        'discard_reason': discardReason?.value,
      },
      'e2ee': {
        'dh_stage': dhStage,
        'agora_encryption_enabled': agoraEncryptionEnabled,
        'encryption_mode': encryptionMode,
        'key_fingerprint': keyFingerprint,
        'emoji_count': emojiCount,
        'is_e2e_verified': isE2eVerified,
      },
      'rtc': {
        'local_uid_assigned': localUidAssigned,
        'remote_uid_joined': remoteUidJoined,
        'reconnect_count': reconnectCount,
        'connection_lost_count': connectionLostCount,
        'encryption_error_count': encryptionErrorCount,
        'last_error_code': lastErrorCode,
        'last_error_message': lastErrorMessage,
      },
      'events': _events.map((e) => e.toJson()).toList(),
    };
  }

  Map<String, dynamic> toJson() => toRedactedJson();
}
