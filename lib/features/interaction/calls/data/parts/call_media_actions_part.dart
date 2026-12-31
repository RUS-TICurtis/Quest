part of '../call_provider.dart';

mixin _CallMediaActionsPart on _CallControllerBase {
  @override
  void _bindHardwareEventStreams() {
    final hw = CallHardwareService.instance;
    _audioRouteSub = hw.audioRouteChanges.listen((route) {
      if (_disposed) return;
      state = state.copyWith(activeAudioRoute: route);
      unawaited(_syncHardwareState());
    });
    _audioFocusSub = hw.audioFocusEvents.listen(_handleAudioFocusEvent);
    _telecomSub = hw.telecomEvents.listen(_handleTelecomEvent);
    _osPipSub = hw.osPipModeChanges.listen((inPip) {
      if (!_disposed) {
        state = state.copyWith(isInOsPip: inPip);
      }
    });
  }

  void _handleAudioFocusEvent(CallAudioFocusEvent event) {
    if (_disposed || !_hasLiveActiveCall) return;
    switch (event) {
      case CallAudioFocusEvent.lostTransient:
        if (!state.isHeldBySystemPhone) {
          _mutedBeforeSystemHold = state.isMuted;
          unawaited(_rtcGateway?.setMicrophoneEnabled(false));
          state = state.copyWith(isHeldBySystemPhone: true, isMuted: true);
        }
      case CallAudioFocusEvent.gained:
        if (state.isHeldBySystemPhone) {
          unawaited(_rtcGateway?.setMicrophoneEnabled(!_mutedBeforeSystemHold));
          state = state.copyWith(
            isHeldBySystemPhone: false,
            isMuted: _mutedBeforeSystemHold,
          );
        }
      case CallAudioFocusEvent.lostPermanent:
        if (state.phase == CallPhase.connected ||
            state.phase == CallPhase.reconnecting) {
          unawaited(endCall(reason: CallDiscardReason.hangup));
        }
    }
  }

  void _handleTelecomEvent(CallTelecomEvent event) {
    if (_disposed) return;
    final current = state.session;
    switch (event.action) {
      case 'answer':
        if (current != null &&
            current.id == event.callId &&
            state.isIncomingRinging) {
          unawaited(acceptIncomingCall(current));
        }
      case 'decline':
        if (event.callId.isNotEmpty) {
          unawaited(declineIncomingCall(event.callId));
        }
      case 'silence':
        silenceIncomingRing();
      case 'end':
        if (current != null &&
            (event.callId.isEmpty || current.id == event.callId)) {
          unawaited(endCall());
        }
      case 'toggle_mute':
        if (event.isMuted != null) {
          if (state.isMuted != event.isMuted) {
            unawaited(toggleMute());
          }
        } else {
          unawaited(toggleMute());
        }
      case 'hold':
        _handleAudioFocusEvent(CallAudioFocusEvent.lostTransient);
      case 'unhold':
        _handleAudioFocusEvent(CallAudioFocusEvent.gained);
    }
  }

  @override
  Future<void> toggleMute() async {
    final next = !state.isMuted;
    await _rtcGateway?.setMicrophoneEnabled(!next);
    state = state.copyWith(isMuted: next);
    unawaited(_syncHardwareState());
  }

  @override
  Future<void> setAudioRoute(CallAudioRoute route) async {
    if (!CallHardwareService.isMobile) return;
    await CallHardwareService.instance.setAudioRoute(route);
    await _rtcGateway?.setSpeakerphoneOn(route == CallAudioRoute.speaker);
    state = state.copyWith(activeAudioRoute: route);
    await _syncHardwareState();
  }

  @override
  Future<void> toggleSpeaker() async {
    if (!CallHardwareService.isMobile) return;
    final nextRoute = state.activeAudioRoute == CallAudioRoute.speaker
        ? CallAudioRoute.earpiece
        : CallAudioRoute.speaker;
    await setAudioRoute(nextRoute);
  }

  @override
  Future<void> refreshAudioRoutes() async {
    if (!CallHardwareService.isMobile) return;
    final routes = await CallHardwareService.instance.getAvailableAudioRoutes();
    if (!_disposed) {
      state = state.copyWith(availableAudioRoutes: routes);
    }
  }

  @override
  Future<void> toggleCamera() async {
    final next = !state.isLocalVideoEnabled;
    if (next && !state.isVideoCallActive && state.phase == CallPhase.connected) {
      await requestVideoUpgrade();
      return;
    }
    if (next && CallHardwareService.isMobile) {
      var camStatus = await Permission.camera.status;
      if (!camStatus.isGranted) {
        camStatus = await Permission.camera.request();
      }
      if (!camStatus.isGranted) return;
    }
    await _rtcGateway?.setCameraEnabled(next);
    state = state.copyWith(isLocalVideoEnabled: next);
    await _syncHardwareState();
  }

  @override
  Future<void> requestVideoUpgrade() async {
    if (state.phase != CallPhase.connected || state.isVideoUpgradePending) {
      return;
    }
    if (CallHardwareService.isMobile) {
      var camStatus = await Permission.camera.status;
      if (!camStatus.isGranted) {
        camStatus = await Permission.camera.request();
      }
      if (!camStatus.isGranted) return;
    }
    state = state.copyWith(isVideoUpgradePending: true);
    await _sendControlSignal({'kind': 'video_upgrade_request'});
  }

  @override
  Future<void> acceptVideoUpgrade() async {
    if (CallHardwareService.isMobile) {
      var camStatus = await Permission.camera.status;
      if (!camStatus.isGranted) {
        camStatus = await Permission.camera.request();
      }
      if (!camStatus.isGranted) {
        await declineVideoUpgrade();
        return;
      }
    }
    await _rtcGateway?.setCameraEnabled(true);
    final shouldPromoteSpeaker =
        state.activeAudioRoute == CallAudioRoute.earpiece;
    if (shouldPromoteSpeaker) {
      await CallHardwareService.instance.setAudioRoute(CallAudioRoute.speaker);
      await _rtcGateway?.setSpeakerphoneOn(true);
    }
    state = state.copyWith(
      incomingVideoUpgradeRequest: false,
      isLocalVideoEnabled: true,
      activeAudioRoute: shouldPromoteSpeaker
          ? CallAudioRoute.speaker
          : state.activeAudioRoute,
    );
    await _sendControlSignal({'kind': 'video_upgrade_accept'});
    await _syncHardwareState();
  }

  @override
  Future<void> declineVideoUpgrade() async {
    state = state.copyWith(incomingVideoUpgradeRequest: false);
    await _sendControlSignal({'kind': 'video_upgrade_decline'});
  }

  @override
  Future<void> downgradeToVoice() async {
    await _rtcGateway?.setCameraEnabled(false);
    state = state.copyWith(
      isLocalVideoEnabled: false,
      isVideoUpgradePending: false,
    );
    await _sendControlSignal({'kind': 'video_downgrade'});
    await _syncHardwareState();
  }

  @override
  Future<void> toggleScreenShare() async {
    if (CallHardwareService.isMobile) return;
    final next = !state.isScreenSharing;
    await _rtcGateway?.setScreenShareEnabled(next);
    state = state.copyWith(isScreenSharing: next);
  }

  @override
  Future<void> switchCamera() async {
    if (!CallHardwareService.isMobile) return;
    await _rtcGateway?.switchCamera();
  }

  @override
  void setMinimized(bool minimized) {
    if (!_disposed) {
      state = state.copyWith(isMinimized: minimized);
    }
  }

  @override
  void setOsPipActive(bool inPip) {
    if (!_disposed) {
      state = state.copyWith(isInOsPip: inPip);
    }
  }

  @override
  Future<void> declineIncomingCall(
    Object sessionOrCallId, {
    CallDiscardReason reason = CallDiscardReason.hangup,
  }) async {
    final String callId;
    CallSession? knownSession;
    if (sessionOrCallId is CallSession) {
      callId = sessionOrCallId.id;
      knownSession = sessionOrCallId;
    } else if (sessionOrCallId is String) {
      callId = sessionOrCallId;
      knownSession = state.session?.id == callId ? state.session : null;
    } else {
      throw ArgumentError.value(
        sessionOrCallId,
        'sessionOrCallId',
        'Expected CallSession or String call ID',
      );
    }

    unawaited(CallHardwareService.instance.silenceRingtone());
    unawaited(AppNotificationService().cancelCallNotification());
    unawaited(
      CallHardwareService.instance.reportCallEnded(
        callId: callId,
        reason: reason.value,
      ),
    );
    unawaited(
      CallHardwareService.instance.setSideKeyInterceptMode(CallSideKeyMode.none),
    );

    final status = reason == CallDiscardReason.missed
        ? CallStatus.missed
        : CallStatus.declined;

    await ref.read(callRepositoryProvider).discardCall(
          callId,
          status: status,
          reason: reason,
          durationSeconds: 0,
          needRating: false,
          needDebug: reason == CallDiscardReason.disconnect,
        );

    final currentUserId = _resolveCurrentUserId();
    if (knownSession != null && currentUserId != null) {
      final resolvedLogStatus = switch (reason) {
        CallDiscardReason.missed => 'missed',
        CallDiscardReason.busy => 'busy',
        _ => 'declined',
      };
      unawaited(
        ref.read(callLogRepositoryProvider).recordCallOutcome(
              session: knownSession,
              currentUserId: currentUserId,
              peer: state.peer,
              resolvedStatus: resolvedLogStatus,
              durationSeconds: 0,
            ),
      );
    }

    if (!_disposed && state.session?.id == callId) {
      await _resetCallRuntimeState();
      if (!_disposed) {
        state = const ActiveCallState();
      }
    }
  }

  @override
  Future<void> endCall({
    CallDiscardReason reason = CallDiscardReason.hangup,
  }) async {
    if (_terminalHandled) {
      return;
    }
    _terminalHandled = true;
    _cancelTimers();

    final session = state.session;
    final callId = session?.id;

    // Caller canceling before peer answers MUST record `missed` rather than `ended/hangup`
    final effectiveReason =
        (state.phase == CallPhase.outgoingRinging &&
                reason == CallDiscardReason.hangup)
            ? CallDiscardReason.missed
            : reason;

    final durationSeconds = _computeDurationSeconds(session, effectiveReason);
    final status = switch (effectiveReason) {
      CallDiscardReason.missed => CallStatus.missed,
      CallDiscardReason.busy => CallStatus.declined,
      CallDiscardReason.hangup || CallDiscardReason.disconnect => CallStatus.ended,
    };

    final wasConnected =
        _connectedAt != null || state.isConnected || durationSeconds > 0;
    final needRating = _shouldSampleRating(
      callId: callId,
      wasConnected: wasConnected,
      reason: effectiveReason,
    );
    final needDebug = effectiveReason == CallDiscardReason.disconnect ||
        state.errorMessage != null ||
        session?.needDebug == true;

    _debugCollector?.markDiscarded(
      status: status,
      reason: effectiveReason,
      durationSeconds: durationSeconds,
    );

    _sessionSub?.cancel();
    _sessionSub = null;
    _signalSub?.cancel();
    _signalSub = null;
    if (callId != null) {
      _activeKeyMaterialByCallId.remove(callId);
      unawaited(
        CallHardwareService.instance.reportCallEnded(
          callId: callId,
          reason: effectiveReason.value,
        ),
      );
    }
    unawaited(CallHardwareService.instance.playTone(CallCueTone.ended));
    unawaited(AppNotificationService().cancelCallNotification());
    unawaited(CallHardwareService.instance.resetAll());
    await _releaseGateway();

    if (callId != null) {
      try {
        await ref.read(callRepositoryProvider).discardCall(
              callId,
              status: status,
              reason: effectiveReason,
              durationSeconds: durationSeconds,
              needRating: needRating,
              needDebug: needDebug,
            );
      } catch (e) {
        debugPrint('[CallController] discardCall notice: $e');
      }
    }

    final currentUserId = _resolveCurrentUserId();
    if (session != null && currentUserId != null) {
      final logStatus = switch (status) {
        CallStatus.missed => 'missed',
        CallStatus.declined =>
          effectiveReason == CallDiscardReason.busy ? 'busy' : 'declined',
        _ => durationSeconds > 0 ? 'completed' : 'missed',
      };
      unawaited(
        ref.read(callLogRepositoryProvider).recordCallOutcome(
              session: session,
              currentUserId: currentUserId,
              peer: state.peer,
              resolvedStatus: logStatus,
              durationSeconds: durationSeconds,
            ),
      );
    }

    if (needDebug) {
      await uploadDebugLogs();
    }

    if (_disposed) return;

    final terminalSession = session?.copyWith(
      status: status,
      discardReason: effectiveReason,
      durationSeconds: durationSeconds,
      needRating: needRating,
      needDebug: needDebug,
      endedAt: DateTime.now().toUtc(),
    );

    state = state.copyWith(
      phase: CallPhase.ended,
      session: terminalSession,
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
      lastDiscardReason: effectiveReason,
      awaitingPostCallRating: needRating,
    );
  }

  @override
  Future<void> submitPostCallRating({
    required int rating,
    required List<String> problemTags,
    String? comment,
    bool userInitiative = false,
  }) async {
    if (rating < 1 || rating > 5) {
      throw ArgumentError.value(rating, 'rating', 'Rating must be between 1 and 5');
    }
    final callId = state.session?.id;
    final raterId = _resolveCurrentUserId();
    if (callId == null || raterId == null) {
      throw StateError('Missing call session or authenticated user for rating');
    }

    state = state.copyWith(isSubmittingRating: true, clearError: true);
    try {
      final repo = ref.read(callRepositoryProvider);
      await repo.submitCallRating(
        CallRating(
          callId: callId,
          raterId: raterId,
          rating: rating,
          problemTags: problemTags,
          comment: comment,
          userInitiative: userInitiative,
        ),
      );
      if ((problemTags.isNotEmpty || rating <= 3) && !state.debugUploaded) {
        await uploadDebugLogs();
      }
      await dismissPostCallSummary();
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(
          isSubmittingRating: false,
          errorMessage: e.toString(),
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> dismissPostCallSummary() async {
    await _resetCallRuntimeState();
    if (!_disposed) {
      state = const ActiveCallState();
    }
  }

  @override
  Future<void> uploadDebugLogs() async {
    final callId = state.session?.id;
    final collector = _debugCollector;
    if (callId == null || collector == null || state.debugUploaded) {
      return;
    }
    try {
      await ref.read(callRepositoryProvider).uploadCallDebugLog(
            callId: callId,
            debugData: collector.toRedactedJson(),
          );
      if (!_disposed) {
        state = state.copyWith(debugUploaded: true);
      }
    } catch (e) {
      debugPrint('[CallController] uploadDebugLogs notice: $e');
    }
  }
}
