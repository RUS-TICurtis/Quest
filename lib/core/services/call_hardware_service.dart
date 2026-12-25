import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum CallSideKeyAction { answer, silence, decline, toggleMute, end }

enum CallSideKeyMode { none, ringing, active }

/// Native hardware bridge for 1:1 calls across Android, iOS, and PC:
/// - Near-ear proximity screen-off (`PROXIMITY_SCREEN_OFF_WAKE_LOCK` on Android,
///   `UIDevice.isProximityMonitoringEnabled` on iOS) for earpiece voice calls.
/// - Keep-screen-on during video calls.
/// - Communication audio mode (`MODE_IN_COMMUNICATION` / `AVAudioSession.voiceChat`).
/// - Android 14+ call foreground service (`QuestCallForegroundService`).
/// - Hardware side-key interception (Volume Up/Down, Headset Hook, Call/End)
///   for answering, silencing, muting, and ending calls.
class CallHardwareService {
  CallHardwareService._();
  static final CallHardwareService instance = CallHardwareService._();

  static const MethodChannel _method =
      MethodChannel('com.quest.quest/call_hardware');
  static const EventChannel _sideKeyChannel =
      EventChannel('com.quest.quest/call_side_keys');

  Stream<CallSideKeyAction>? _sideKeyStream;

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

  Future<void> startCallForegroundService({
    required String peerName,
    required bool isVideo,
  }) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod('startCallForegroundService', {
        'peerName': peerName,
        'isVideo': isVideo,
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
      setProximityEnabled(false),
      setKeepScreenOn(false),
      setCallAudioMode(false),
      setSideKeyInterceptMode(CallSideKeyMode.none),
      stopCallForegroundService(),
    ]);
  }
}
