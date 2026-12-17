import 'package:agora_rtc_engine/agora_rtc_engine.dart';

/// Abstraction over Agora RTC Engine for 1:1 calls (enables unit testing & mocking).
abstract interface class CallRtcGateway {
  RtcEngine? get rawEngine;

  Future<void> initialize({
    required String appId,
    required RtcEngineEventHandler eventHandler,
  });

  Future<void> enableEncryption({
    required bool enabled,
    required EncryptionConfig config,
  });

  Future<void> enableAudio();

  Future<void> setEnableSpeakerphone(bool enabled);

  Future<void> enableVideo();

  Future<void> startPreview();

  Future<void> joinChannel({
    required String token,
    required String channelId,
    required int uid,
    required ChannelMediaOptions options,
  });

  Future<void> muteLocalAudioStream(bool muted);

  Future<void> enableLocalVideo(bool enabled);

  Future<void> switchCamera();

  Future<void> renewToken(String token);

  Future<void> leaveChannel();

  Future<void> release();
}

/// Production Agora RTC Engine implementation of [CallRtcGateway].
class AgoraCallRtcGateway implements CallRtcGateway {
  RtcEngine? _engine;
  RtcEngineEventHandler? _handler;

  @override
  RtcEngine? get rawEngine => _engine;

  @override
  Future<void> initialize({
    required String appId,
    required RtcEngineEventHandler eventHandler,
  }) async {
    final engine = createAgoraRtcEngine();
    await engine.initialize(
      RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ),
    );
    engine.registerEventHandler(eventHandler);
    _engine = engine;
    _handler = eventHandler;
  }

  @override
  Future<void> enableEncryption({
    required bool enabled,
    required EncryptionConfig config,
  }) async {
    await _engine?.enableEncryption(enabled: enabled, config: config);
  }

  @override
  Future<void> enableAudio() async {
    await _engine?.enableAudio();
  }

  @override
  Future<void> setEnableSpeakerphone(bool enabled) async {
    await _engine?.setEnableSpeakerphone(enabled);
  }

  @override
  Future<void> enableVideo() async {
    await _engine?.enableVideo();
  }

  @override
  Future<void> startPreview() async {
    await _engine?.startPreview();
  }

  @override
  Future<void> joinChannel({
    required String token,
    required String channelId,
    required int uid,
    required ChannelMediaOptions options,
  }) async {
    await _engine?.joinChannel(
      token: token,
      channelId: channelId,
      uid: uid,
      options: options,
    );
  }

  @override
  Future<void> muteLocalAudioStream(bool muted) async {
    await _engine?.muteLocalAudioStream(muted);
  }

  @override
  Future<void> enableLocalVideo(bool enabled) async {
    await _engine?.enableLocalVideo(enabled);
  }

  @override
  Future<void> switchCamera() async {
    await _engine?.switchCamera();
  }

  @override
  Future<void> renewToken(String token) async {
    await _engine?.renewToken(token);
  }

  @override
  Future<void> leaveChannel() async {
    await _engine?.leaveChannel();
  }

  @override
  Future<void> release() async {
    final engine = _engine;
    _engine = null;
    if (engine != null) {
      if (_handler != null) {
        engine.unregisterEventHandler(_handler!);
        _handler = null;
      }
      await engine.leaveChannel();
      await engine.release();
    }
  }
}
