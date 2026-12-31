import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum CallSideKeyAction { answer, silence, decline, toggleMute, end }

enum CallSideKeyMode { none, ringing, active }

enum CallAudioRoute { earpiece, speaker, bluetooth, wiredHeadset }

enum CallCueTone { ringback, busy, reconnecting, ended }

enum CallAudioFocusEvent { gained, lostTransient, lostPermanent }

class CallAudioRouteInfo {
  final CallAudioRoute route;
  final String label;

  const CallAudioRouteInfo({
    required this.route,
    required this.label,
  });

  static CallAudioRoute parseRoute(String? raw) {
    switch (raw?.toLowerCase()) {
      case 'speaker':
        return CallAudioRoute.speaker;
      case 'bluetooth':
        return CallAudioRoute.bluetooth;
      case 'wired':
      case 'wired_headset':
      case 'wiredheadset':
        return CallAudioRoute.wiredHeadset;
      case 'earpiece':
      default:
        return CallAudioRoute.earpiece;
    }
  }
}

class CallTelecomEvent {
  final String callId;
  final String action;
  final bool? isMuted;

  const CallTelecomEvent({
    required this.callId,
    required this.action,
    this.isMuted,
  });
}

/// Native hardware bridge for 1:1 calls across Android, iOS, and Desktop:
/// - Android self-managed `TelecomManager` / `QuestConnectionService`
/// - Native OS ringtone (`RingtoneManager`), vibrator, and subtle call cues
/// - Near-ear proximity screen-off (`PROXIMITY_SCREEN_OFF_WAKE_LOCK` / iOS)
/// - Keep-screen-on during video calls
/// - Communication audio mode, `OnAudioFocusChangeListener`, & audio routes
/// - Android 14+ call foreground service (`QuestCallForegroundService`)
/// - OS-precedent hardware side-key policy (`QuestSideButtonPolicy`)
/// - Native Android Picture-in-Picture (`enterPictureInPictureMode`)
class CallHardwareService {
  CallHardwareService._();
  static final CallHardwareService instance = CallHardwareService._();

  static const MethodChannel _method =
      MethodChannel('com.quest.quest/call_hardware');
  static const EventChannel _sideKeyChannel =
      EventChannel('com.quest.quest/call_side_keys');
  static const EventChannel _hardwareEventsChannel =
      EventChannel('com.quest.quest/call_hardware_events');

  Stream<CallSideKeyAction>? _sideKeyStream;
  Stream<Map<String, dynamic>>? _hardwareEventStream;

  static bool get isMobile =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;

  Stream<CallSideKeyAction> get sideKeyActions {
    if (!isAndroid) return const Stream.empty();
    _sideKeyStream ??= _sideKeyChannel
        .receiveBroadcastStream()
        .map((event) => switch (event?.toString()) {
              'answer' => CallSideKeyAction.answer,
              'silence' => CallSideKeyAction.silence,
              'decline' => CallSideKeyAction.decline,
              'toggle_mute' => CallSideKeyAction.toggleMute,
              'end' => CallSideKeyAction.end,
              _ => null,
            })
        .where((e) => e != null)
        .cast<CallSideKeyAction>()
        .asBroadcastStream();
    return _sideKeyStream!;
  }

  Stream<Map<String, dynamic>> get _rawHardwareEvents {
    if (!isAndroid) return const Stream.empty();
    _hardwareEventStream ??= _hardwareEventsChannel
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .asBroadcastStream();
    return _hardwareEventStream!;
  }

  Stream<CallAudioRoute> get audioRouteChanges => _rawHardwareEvents
      .where((e) => e['kind'] == 'audio_route')
      .map((e) => CallAudioRouteInfo.parseRoute(e['route']?.toString()));

  Stream<CallAudioFocusEvent> get audioFocusEvents => _rawHardwareEvents
      .where((e) => e['kind'] == 'audio_focus')
      .map((e) => switch (e['state']?.toString()) {
            'gained' => CallAudioFocusEvent.gained,
            'lost_permanent' => CallAudioFocusEvent.lostPermanent,
            _ => CallAudioFocusEvent.lostTransient,
          });

  Stream<CallTelecomEvent> get telecomEvents => _rawHardwareEvents
      .where((e) => e['kind'] == 'telecom')
      .map(
        (e) => CallTelecomEvent(
          callId: e['callId']?.toString() ?? '',
          action: e['action']?.toString() ?? '',
          isMuted: e['isMuted'] as bool?,
        ),
      );

  Stream<bool> get osPipModeChanges => _rawHardwareEvents
      .where((e) => e['kind'] == 'pip_mode')
      .map((e) => e['isInPip'] == true);

  Stream<String> get launchRoutes => _rawHardwareEvents
      .where((e) => e['kind'] == 'launch_route' && e['route'] is String)
      .map((e) => e['route'].toString());

  Future<String?> consumePendingCallRoute() async {
    if (!isAndroid) return null;
    try {
      return await _method.invokeMethod<String>('consumePendingCallRoute');
    } catch (_) {
      return null;
    }
  }

  Future<void> setProximityEnabled(bool enabled) async {
    if (!isMobile) return;
    try {
      await _method.invokeMethod('setProximityEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  Future<void> setKeepScreenOn(bool enabled) async {
    if (!isMobile) return;
    try {
      await _method.invokeMethod('setKeepScreenOn', {'enabled': enabled});
    } catch (_) {}
  }

  Future<void> setCallAudioMode(bool inCall) async {
    if (!isMobile) return;
    try {
      await _method.invokeMethod('setCallAudioMode', {'inCall': inCall});
    } catch (_) {}
  }

  Future<void> setSideKeyInterceptMode(CallSideKeyMode mode) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('setSideKeyInterceptMode', {
        'mode': mode.name,
      });
    } catch (_) {}
  }

  Future<void> reportIncomingCall({
    required String callId,
    required String callerName,
    required bool isVideo,
    String? callerAvatarUrl,
  }) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('reportIncomingCall', {
        'callId': callId,
        'callerName': callerName,
        'isVideo': isVideo,
        'callerAvatarUrl': callerAvatarUrl,
      });
    } catch (_) {}
  }

  Future<void> reportOutgoingCall({
    required String callId,
    required String peerName,
    required bool isVideo,
  }) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('reportOutgoingCall', {
        'callId': callId,
        'peerName': peerName,
        'isVideo': isVideo,
      });
    } catch (_) {}
  }

  Future<void> reportCallConnected({required String callId}) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('reportCallConnected', {'callId': callId});
    } catch (_) {}
  }

  Future<void> reportCallEnded({
    required String callId,
    String reason = 'hangup',
  }) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('reportCallEnded', {
        'callId': callId,
        'reason': reason,
      });
    } catch (_) {}
  }

  Future<void> startRingtone() async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('startRingtone');
    } catch (_) {}
  }

  Future<void> silenceRingtone() async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('silenceRingtone');
    } catch (_) {}
  }

  Future<void> playTone(CallCueTone tone) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('playTone', {'tone': tone.name});
    } catch (_) {}
  }

  Future<void> stopTones() async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('stopTones');
    } catch (_) {}
  }

  Future<List<CallAudioRouteInfo>> getAvailableAudioRoutes() async {
    if (!isAndroid) {
      return const [
        CallAudioRouteInfo(route: CallAudioRoute.earpiece, label: 'Phone'),
        CallAudioRouteInfo(route: CallAudioRoute.speaker, label: 'Speaker'),
      ];
    }
    try {
      final raw = await _method.invokeMethod<List<dynamic>>(
        'getAvailableAudioRoutes',
      );
      if (raw == null || raw.isEmpty) {
        return const [
          CallAudioRouteInfo(route: CallAudioRoute.earpiece, label: 'Phone'),
          CallAudioRouteInfo(route: CallAudioRoute.speaker, label: 'Speaker'),
        ];
      }
      return raw.whereType<Map>().map((entry) {
        final route = CallAudioRouteInfo.parseRoute(entry['route']?.toString());
        final label = entry['label']?.toString() ?? route.name;
        return CallAudioRouteInfo(route: route, label: label);
      }).toList();
    } catch (_) {
      return const [
        CallAudioRouteInfo(route: CallAudioRoute.earpiece, label: 'Phone'),
        CallAudioRouteInfo(route: CallAudioRoute.speaker, label: 'Speaker'),
      ];
    }
  }

  Future<void> setAudioRoute(CallAudioRoute route) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('setAudioRoute', {'route': route.name});
    } catch (_) {}
  }

  Future<bool> enterAndroidPip({
    int aspectWidth = 9,
    int aspectHeight = 16,
  }) async {
    if (!isAndroid) return false;
    try {
      final entered = await _method.invokeMethod<bool>('enterAndroidPip', {
        'aspectWidth': aspectWidth,
        'aspectHeight': aspectHeight,
      });
      return entered == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> setAutoPipEnabled(bool enabled) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('setAutoPipEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  Future<void> startCallForegroundService({
    String callId = '',
    required String peerName,
    required bool isVideo,
    bool isMuted = false,
  }) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('startCallForegroundService', {
        'callId': callId,
        'peerName': peerName,
        'isVideo': isVideo,
        'isMuted': isMuted,
      });
    } catch (_) {}
  }

  Future<void> stopCallForegroundService() async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('stopCallForegroundService');
    } catch (_) {}
  }

  Future<void> resetAll() async {
    await Future.wait([
      silenceRingtone(),
      stopTones(),
      setAutoPipEnabled(false),
      setProximityEnabled(false),
      setKeepScreenOn(false),
      setCallAudioMode(false),
      setSideKeyInterceptMode(CallSideKeyMode.none),
      stopCallForegroundService(),
    ]);
  }
}
