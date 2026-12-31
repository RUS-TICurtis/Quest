part of '../call_provider.dart';

mixin _CallRtcLifecyclePart on _CallControllerBase {
  @override
  Future<void> _syncHardwareState() async {
    if (!CallHardwareService.isMobile) return;
    final hw = CallHardwareService.instance;
    final phase = state.phase;
    final session = state.session;
    final isVideoActive = state.isVideoCallActive;

    try {
      if (phase == CallPhase.idle || phase == CallPhase.ended) {
        await hw.setAutoPipEnabled(false);
        await hw.setKeepScreenOn(false);
        await hw.setProximityEnabled(false);
        await hw.setSideKeyInterceptMode(CallSideKeyMode.none);
        return;
      }

      if (phase == CallPhase.incomingRinging ||
          phase == CallPhase.incomingSilenced) {
        await hw.setSideKeyInterceptMode(CallSideKeyMode.ringing);
        await hw.setKeepScreenOn(true);
        await hw.setProximityEnabled(false);
        return;
      }

      await hw.setSideKeyInterceptMode(CallSideKeyMode.active);
      await hw.setKeepScreenOn(isVideoActive);
      final enableProximity = phase == CallPhase.connected &&
          !isVideoActive &&
          state.activeAudioRoute == CallAudioRoute.earpiece;
      await hw.setProximityEnabled(enableProximity);
      await hw.setAutoPipEnabled(phase == CallPhase.connected && isVideoActive);

      if ((phase == CallPhase.connecting || phase == CallPhase.connected) &&
          session != null) {
        await hw.startCallForegroundService(
          callId: session.id,
          peerName: state.peer?.displayName ?? 'Quest Call',
          isVideo: isVideoActive,
          isMuted: state.isMuted,
        );
      }
    } catch (e) {
      debugPrint('[CallController] _syncHardwareState notice: $e');
    }
  }

  @override
  Future<void> _prepareRtcGateway(CallSession session) async {
    try {
      final isVideo = session.callType == CallType.video;
      final checkPerms = ref.read(callPermissionCheckerProvider);
      final granted = await checkPerms(isVideo);
      if (!granted) {
        throw Exception('Microphone permission is required for calls');
      }

      final creds = await ref
          .read(callRepositoryProvider)
          .fetchRtcCredentials(session.id, channelId: session.channelId);
      if (_disposed || _terminalHandled) return;

      bool effectiveVideo = isVideo;
      if (isVideo && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        try {
          final camStatus = await Permission.camera.status;
          if (!camStatus.isGranted) {
            effectiveVideo = false;
            if (!_disposed) {
              state = state.copyWith(isLocalVideoEnabled: false);
            }
          }
        } catch (_) {}
      }

      await _releaseGateway();
      final gateway = ref.read(callRtcGatewayProvider)();

      if (_disposed || _terminalHandled) {
        await gateway.release();
        return;
      }

      _rtcGateway = gateway;
      _pendingCredentials = creds;
      if (!effectiveVideo && !_disposed) {
        state = state.copyWith(isLocalVideoEnabled: false);
      }
    } catch (e) {
      debugPrint('[CallController] _prepareRtcGateway failed: $e');
      _debugCollector?.recordError(e.toString());
      if (!_disposed) {
        state = state.copyWith(
          phase: CallPhase.ended,
          errorMessage: e.toString(),
        );
      }
    }
  }

  @override
  Future<void> _joinRtcWithMaterial(
    CallSession session,
    E2eKeyMaterial? material,
  ) async {
    if (_prepareFuture != null) {
      await _prepareFuture;
    }
    if (_disposed || _terminalHandled || _rtcJoined) return;

    final gateway = _rtcGateway;
    final creds = _pendingCredentials;
    if (gateway == null || creds == null) {
      return;
    }

    E2EEOptions? e2eeOptions;
    if (material != null) {
      try {
        final keyProvider = await BaseKeyProvider.create(sharedKey: true);
        await keyProvider.setKey(material.agoraEncryptionKey);
        e2eeOptions = E2EEOptions(keyProvider: keyProvider);
        _debugCollector?.updateE2eState(
          agoraEncryptionEnabled: true,
          encryptionMode: 'livekit-aes-gcm',
        );
        _debugCollector?.recordEvent('livekit_e2ee_enabled', {
          'encryption_mode': 'livekit-aes-gcm',
        });
      } catch (e) {
        debugPrint('[CallController] LiveKit E2EE init failed: $e');
        _debugCollector?.recordError('E2EE init failed: $e');
        if (!_disposed) {
          state = state.copyWith(
            isE2eVerified: false,
            errorMessage: 'Could not start encrypted call',
          );
        }
        await endCall(reason: CallDiscardReason.disconnect);
        return;
      }
    }

    final isVideo = session.callType == CallType.video;
    final effectiveVideo = isVideo && state.isLocalVideoEnabled;
    final callbacks = CallRtcCallbacks(
      onConnected: () {
        if (_disposed) return;
        _debugCollector?.markRtcLocalJoined(0);
        unawaited(CallHardwareService.instance.stopTones());
        unawaited(
          CallHardwareService.instance.reportCallConnected(callId: session.id),
        );
        state = state.copyWith(
          phase: CallPhase.connected,
          room: gateway.room,
        );
        _startHeartbeat(session.id);
        if (CallHardwareService.isMobile) {
          unawaited(() async {
            try {
              await CallHardwareService.instance.setCallAudioMode(true);
              await CallHardwareService.instance
                  .setAudioRoute(state.activeAudioRoute);
              await _rtcGateway?.setSpeakerphoneOn(state.isSpeakerOn);
              await _syncHardwareState();
            } catch (e) {
              debugPrint('[CallController] call hardware setup notice: $e');
            }
          }());
        }
      },
      onRemoteJoined: (participantId) {
        if (_disposed) return;
        _peerDropGraceTimer?.cancel();
        _peerDropGraceTimer = null;
        _connectedAt ??= DateTime.now();
        _debugCollector?.markRtcRemoteJoined(participantId.hashCode & 0x7fffffff);
        state = state.copyWith(
          room: gateway.room,
          remoteParticipantId: participantId,
          connectedAt: _connectedAt,
          isPeerReconnecting: false,
          isRemoteVideoEnabled: isVideo,
        );
      },
      onRemoteLeft: (participantId) {
        if (_disposed || _terminalHandled) return;
        state = state.copyWith(
          isPeerReconnecting: true,
          isRemoteVideoEnabled: false,
          isPeerSpeaking: false,
        );
        _peerDropGraceTimer?.cancel();
        _peerDropGraceTimer = Timer(const Duration(seconds: 15), () {
          if (_disposed || _terminalHandled) return;
          state = state.copyWith(
            clearRemoteParticipantId: true,
            isPeerReconnecting: false,
          );
          unawaited(endCall(reason: CallDiscardReason.hangup));
        });
      },
      onRemoteVideoChanged: (active) {
        if (_disposed) return;
        state = state.copyWith(
          room: gateway.room,
          isRemoteVideoEnabled: active,
        );
        unawaited(_syncHardwareState());
      },
      onActiveSpeakersChanged: (localSpeaking, peerSpeaking) {
        if (_disposed) return;
        if (state.isLocalSpeaking != localSpeaking ||
            state.isPeerSpeaking != peerSpeaking) {
          state = state.copyWith(
            isLocalSpeaking: localSpeaking,
            isPeerSpeaking: peerSpeaking,
          );
        }
      },
      onReconnecting: () {
        if (_disposed) return;
        _hadQualityDegradation = true;
        _debugCollector?.incrementConnectionLost();
        unawaited(CallHardwareService.instance.playTone(CallCueTone.reconnecting));
        state = state.copyWith(
          phase: CallPhase.reconnecting,
          clearError: true,
        );
        _reconnectTimeoutTimer?.cancel();
        _reconnectTimeoutTimer = Timer(const Duration(seconds: 30), () {
          if (_disposed || _terminalHandled || !state.isReconnecting) return;
          unawaited(endCall(reason: CallDiscardReason.disconnect));
        });
      },
      onReconnected: () {
        if (_disposed) return;
        _reconnectTimeoutTimer?.cancel();
        _reconnectTimeoutTimer = null;
        unawaited(CallHardwareService.instance.stopTones());
        _debugCollector?.incrementReconnect();
        state = state.copyWith(
          phase: CallPhase.connected,
          clearError: true,
        );
        unawaited(() async {
          await _rtcGateway?.setMicrophoneEnabled(!state.isMuted);
          if (state.isLocalVideoEnabled) {
            await _rtcGateway?.setCameraEnabled(true);
          }
          if (CallHardwareService.isMobile) {
            await CallHardwareService.instance
                .setAudioRoute(state.activeAudioRoute);
            await _rtcGateway?.setSpeakerphoneOn(state.isSpeakerOn);
          }
          await _syncHardwareState();
        }());
      },
      onConnectionQualityChanged: (quality) {
        if (_disposed) return;
        if (quality == ConnectionQuality.poor ||
            quality == ConnectionQuality.lost) {
          _hadQualityDegradation = true;
        }
        state = state.copyWith(connectionQuality: quality);
      },
      onDisconnected: (reason) {
        if (_disposed || _terminalHandled) return;
        unawaited(endCall(reason: CallDiscardReason.disconnect));
      },
      onError: (msg) {
        debugPrint('[CallController] LiveKit error: $msg');
        _debugCollector?.recordError(msg);
      },
    );

    try {
      await gateway.connect(
        url: creds.url,
        token: creds.token,
        enableVideo: effectiveVideo,
        e2eeOptions: e2eeOptions,
        callbacks: callbacks,
      );
    } catch (e) {
      if (creds.fallbackUrl.isNotEmpty && creds.fallbackUrl != creds.url) {
        debugPrint(
          '[CallController] Primary LiveKit URL failed ($e), trying fallback...',
        );
        await gateway.connect(
          url: creds.fallbackUrl,
          token: creds.token,
          enableVideo: effectiveVideo,
          e2eeOptions: e2eeOptions,
          callbacks: callbacks,
        );
      } else {
        rethrow;
      }
    }
    _rtcJoined = true;

    if (!_disposed) {
      state = state.copyWith(
        phase: CallPhase.connected,
        room: gateway.room,
        isMuted: false,
        isLocalVideoEnabled: effectiveVideo,
      );
    }
  }

  void _startHeartbeat(String callId) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_disposed || _terminalHandled || state.phase != CallPhase.connected) {
        return;
      }
      unawaited(ref.read(callRepositoryProvider).touchCallHeartbeat(callId));
    });
  }

  @override
  Future<void> _handleRemoteTerminal(CallSession updated) async {
    if (_terminalHandled) return;
    _terminalHandled = true;
    _cancelTimers();

    final inferredReason = updated.discardReason ??
        (updated.status == CallStatus.missed
            ? CallDiscardReason.missed
            : CallDiscardReason.hangup);

    final computedDuration = updated.durationSeconds > 0
        ? updated.durationSeconds
        : _computeDurationSeconds(updated, inferredReason);

    final wasConnected =
        _connectedAt != null || state.isConnected || computedDuration > 0;
    final shouldRate = updated.needRating ||
        _shouldSampleRating(
          callId: updated.id,
          wasConnected: wasConnected,
          reason: inferredReason,
        );

    _debugCollector?.markDiscarded(
      status: updated.status,
      reason: inferredReason,
      durationSeconds: computedDuration,
    );

    _sessionSub?.cancel();
    _sessionSub = null;
    _signalSub?.cancel();
    _signalSub = null;
    _activeKeyMaterialByCallId.remove(updated.id);

    unawaited(
      CallHardwareService.instance.reportCallEnded(
        callId: updated.id,
        reason: inferredReason.value,
      ),
    );
    unawaited(
      CallHardwareService.instance.playTone(
        inferredReason == CallDiscardReason.busy
            ? CallCueTone.busy
            : CallCueTone.ended,
      ),
    );
    unawaited(AppNotificationService().cancelCallNotification());
    unawaited(CallHardwareService.instance.resetAll());
    await _releaseGateway();

    final currentUserId = _resolveCurrentUserId();
    if (currentUserId != null) {
      final logStatus = switch (updated.status) {
        CallStatus.missed => 'missed',
        CallStatus.declined =>
          inferredReason == CallDiscardReason.busy ? 'busy' : 'declined',
        _ => computedDuration > 0 ? 'completed' : 'missed',
      };
      unawaited(
        ref.read(callLogRepositoryProvider).recordCallOutcome(
              session: updated,
              currentUserId: currentUserId,
              peer: state.peer,
              resolvedStatus: logStatus,
              durationSeconds: computedDuration,
            ),
      );
    }

    if (updated.needDebug ||
        inferredReason == CallDiscardReason.disconnect ||
        state.errorMessage != null) {
      await uploadDebugLogs();
    }

    if (!_disposed) {
      state = state.copyWith(
        phase: CallPhase.ended,
        session: updated.copyWith(durationSeconds: computedDuration),
        isPeerReconnecting: false,
        isHeldBySystemPhone: false,
        isScreenSharing: false,
        isLocalSpeaking: false,
        isPeerSpeaking: false,
        isVideoUpgradePending: false,
        incomingVideoUpgradeRequest: false,
        isMinimized: false,
        isInOsPip: false,
        connectionQuality: ConnectionQuality.unknown,
        clearRoom: true,
        clearRemoteParticipantId: true,
        clearConnectedAt: true,
        lastDiscardReason: inferredReason,
        awaitingPostCallRating: shouldRate,
      );
    }
  }

  @override
  int _computeDurationSeconds(CallSession? session, CallDiscardReason reason) {
    if (reason == CallDiscardReason.missed || reason == CallDiscardReason.busy) {
      return 0;
    }
    final start = _connectedAt ?? session?.answeredAt;
    if (start == null) {
      return session?.durationSeconds ?? 0;
    }
    final diff = DateTime.now().difference(start).inSeconds;
    return diff < 0 ? 0 : diff;
  }

  @override
  Future<void> _releaseGateway() async {
    final gateway = _rtcGateway;
    _rtcGateway = null;
    if (gateway != null) {
      try {
        await gateway.release();
      } catch (e) {
        debugPrint('[CallController] Gateway release notice: $e');
      }
    }
  }

  @override
  Future<void> _resetCallRuntimeState() async {
    unawaited(AppNotificationService().cancelCallNotification());
    unawaited(CallHardwareService.instance.resetAll());
    _cancelTimers();
    await _sessionSub?.cancel();
    _sessionSub = null;
    await _signalSub?.cancel();
    _signalSub = null;
    await _releaseGateway();
    _seenSignalIds.clear();
    _localKeyPair = null;
    _isCaller = false;
    _dhCompleted = false;
    _rtcJoined = false;
    _terminalHandled = false;
    _hadQualityDegradation = false;
    _mutedBeforeSystemHold = false;
    _prepareFuture = null;
    _pendingCredentials = null;
    _debugCollector = null;
    _connectedAt = null;
  }
}
