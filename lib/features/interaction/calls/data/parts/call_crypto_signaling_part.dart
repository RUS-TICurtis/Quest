part of '../call_provider.dart';

mixin _CallCryptoSignalingPart on _CallControllerBase {
  @override
  void _startRingTimeout(String callId) {
    _ringTimeoutTimer?.cancel();
    final timeout = ref.read(callRingTimeoutProvider);
    _ringTimeoutTimer = Timer(timeout, () {
      if (_disposed || _terminalHandled) return;
      final current = state.session;
      if (current != null &&
          current.id == callId &&
          current.status == CallStatus.ringing) {
        unawaited(endCall(reason: CallDiscardReason.missed));
      }
    });
  }

  @override
  void _startCalleeRingTimeout(String callId) {
    _ringTimeoutTimer?.cancel();
    final timeout = ref.read(callRingTimeoutProvider);
    _ringTimeoutTimer = Timer(timeout, () {
      if (_disposed || _terminalHandled) return;
      final current = state.session;
      if (current != null &&
          current.id == callId &&
          state.isIncomingRinging) {
        unawaited(declineIncomingCall(current, reason: CallDiscardReason.missed));
      }
    });
  }

  @override
  void _startHandshakeTimeout(String callId) {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = Timer(const Duration(seconds: 20), () {
      if (_disposed || _terminalHandled || _dhCompleted) return;
      final current = state.session;
      if (current != null && current.id == callId) {
        if (!_disposed) {
          state = state.copyWith(errorMessage: 'Call setup timed out');
        }
        unawaited(endCall(reason: CallDiscardReason.disconnect));
      }
    });
  }

  @override
  void _subscribeToSessionAndSignals(String callId) {
    final repo = ref.read(callRepositoryProvider);

    _sessionSub?.cancel();
    _sessionSub = repo.watchCallSession(callId).listen(
      (updated) {
        if (updated == null || _disposed) return;
        unawaited(_handleSessionUpdate(updated));
      },
      onError: (Object err) {
        debugPrint('[CallController] session stream error: $err');
      },
    );

    _signalSub?.cancel();
    _signalSub = repo.watchSignalingData(callId).listen(
      (signals) {
        if (_disposed) return;
        final currentUserId = _resolveCurrentUserId();
        for (final signal in signals) {
          if (_seenSignalIds.contains(signal.id)) continue;
          _seenSignalIds.add(signal.id);
          if (currentUserId != null && signal.senderId == currentUserId) {
            continue;
          }
          Uint8List decoded;
          try {
            decoded = Uint8List.fromList(base64Decode(signal.payload));
          } catch (_) {
            decoded = Uint8List.fromList(utf8.encode(signal.payload));
          }
          _debugCollector?.recordEvent(
            'signaling_received',
            {'byte_length': decoded.length},
          );
          _handleControlSignalIfApplicable(decoded);
          if (!_signalingController.isClosed) {
            _signalingController.add(decoded);
          }
        }
      },
      onError: (Object err) {
        debugPrint('[CallController] signaling stream error: $err');
      },
    );
  }

  void _handleControlSignalIfApplicable(Uint8List decoded) {
    try {
      final raw = utf8.decode(decoded);
      if (!raw.startsWith('{')) return;
      final parsed = jsonDecode(raw);
      if (parsed is! Map) return;
      final kind = parsed['kind']?.toString();
      switch (kind) {
        case 'video_upgrade_request':
          if (!_disposed && state.phase == CallPhase.connected) {
            state = state.copyWith(incomingVideoUpgradeRequest: true);
          }
        case 'video_upgrade_accept':
          if (!_disposed && state.phase == CallPhase.connected) {
            unawaited(() async {
              await _rtcGateway?.setCameraEnabled(true);
              if (state.activeAudioRoute == CallAudioRoute.earpiece) {
                await CallHardwareService.instance
                    .setAudioRoute(CallAudioRoute.speaker);
                await _rtcGateway?.setSpeakerphoneOn(true);
              }
              if (!_disposed) {
                state = state.copyWith(
                  isVideoUpgradePending: false,
                  isLocalVideoEnabled: true,
                  activeAudioRoute:
                      state.activeAudioRoute == CallAudioRoute.earpiece
                          ? CallAudioRoute.speaker
                          : state.activeAudioRoute,
                );
              }
              await _syncHardwareState();
            }());
          }
        case 'video_upgrade_decline':
          if (!_disposed) {
            state = state.copyWith(
              isVideoUpgradePending: false,
              errorMessage: 'Peer declined video switch',
            );
          }
        case 'video_downgrade':
          if (!_disposed) {
            state = state.copyWith(
              incomingVideoUpgradeRequest: false,
              isRemoteVideoEnabled: false,
            );
            unawaited(_syncHardwareState());
          }
      }
    } catch (_) {
      // Non-JSON signaling payloads pass through untouched
    }
  }

  Future<void> _handleSessionUpdate(CallSession updated) async {
    final prev = state.session;
    if (!_disposed) {
      state = state.copyWith(session: updated);
    }

    if (updated.receivedAt != null && prev?.receivedAt == null) {
      _debugCollector?.markReceivedAck(updated.receivedAt);
    }

    if (updated.isTerminal) {
      await _handleRemoteTerminal(updated);
      return;
    }

    // If callee was viewing incoming ringing screen and answered on another device
    if (state.isIncomingRinging && updated.status == CallStatus.accepted) {
      unawaited(CallHardwareService.instance.silenceRingtone());
      unawaited(AppNotificationService().cancelCallNotification());
      if (!_disposed) {
        state = state.copyWith(
          phase: CallPhase.ended,
          errorMessage: 'Call answered on another device',
        );
      }
      return;
    }

    if (updated.status == CallStatus.accepted) {
      _ringTimeoutTimer?.cancel();
      _ringTimeoutTimer = null;
      unawaited(CallHardwareService.instance.stopTones());
      _debugCollector?.markAnswered(updated.answeredAt);
      if (!_disposed && state.phase == CallPhase.outgoingRinging) {
        state = state.copyWith(phase: CallPhase.connecting);
      }

      if (_isCaller && !_dhCompleted) {
        if (updated.gB != null && _localKeyPair != null) {
          await _completeCallerDh(updated);
        } else if (updated.gB == null && updated.gAHash == null) {
          _dhCompleted = true;
          await _joinRtcWithMaterial(updated, null);
        }
      } else if (!_isCaller && !_dhCompleted && updated.gA != null) {
        await _completeCalleeDh(updated);
      }
    }
  }

  Future<void> _completeCallerDh(CallSession updated) async {
    if (_dhCompleted || _localKeyPair == null || updated.gB == null) return;
    _dhCompleted = true;

    final crypto = ref.read(callCryptoServiceProvider);
    final repo = ref.read(callRepositoryProvider);

    try {
      final gBBytes = crypto.hexToBytes(updated.gB!);
      if (!crypto.validatePeerPublicKeyBytes(gBBytes)) {
        await _abortForSecurityFailure(
          updated,
          'Peer DH public key g_b failed range validation',
        );
        return;
      }

      final material = crypto.deriveCallMaterial(
        privateExponent: _localKeyPair!.privateExponent,
        peerPublicBytes: gBBytes,
        gABytes: _localKeyPair!.publicBytes256,
        callId: updated.id,
      );
      _activeKeyMaterialByCallId[updated.id] = material;

      _debugCollector?.updateE2eState(
        dhStage: 'verified',
        keyFingerprint: material.keyFingerprint,
        emojiCount: material.emojiFingerprint.length,
        isE2eVerified: true,
      );
      _debugCollector?.recordEvent('dh_verified', {
        'key_fingerprint': material.keyFingerprint,
        'emoji_count': material.emojiFingerprint.length,
      });

      await repo.confirmCallWithKey(
        updated.id,
        gA: _localKeyPair!.publicHex,
        keyFingerprint: material.keyFingerprint,
      );

      if (_disposed) return;
      final confirmedSession = updated.copyWith(
        gA: _localKeyPair!.publicHex,
        keyFingerprint: material.keyFingerprint,
      );
      state = state.copyWith(
        session: confirmedSession,
        emojiFingerprint: material.emojiFingerprint,
        keyFingerprint: material.keyFingerprint,
        isE2eVerified: true,
      );

      await _joinRtcWithMaterial(confirmedSession, material);
    } catch (e) {
      await _abortForSecurityFailure(updated, 'Caller DH exchange failed: $e');
    }
  }

  @override
  Future<void> _completeCalleeDh(CallSession updated) async {
    if (_dhCompleted || _localKeyPair == null || updated.gA == null) return;
    _dhCompleted = true;
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;

    final crypto = ref.read(callCryptoServiceProvider);

    try {
      final gABytes = crypto.hexToBytes(updated.gA!);
      final expectedHash = updated.gAHash;
      if (expectedHash == null || !crypto.verifyGAHash(gABytes, expectedHash)) {
        await _abortForSecurityFailure(
          updated,
          'Security verification failed: g_a hash mismatch',
        );
        return;
      }

      if (!crypto.validatePeerPublicKeyBytes(gABytes)) {
        await _abortForSecurityFailure(
          updated,
          'Security verification failed: g_a out of safe DH bounds',
        );
        return;
      }

      final material = crypto.deriveCallMaterial(
        privateExponent: _localKeyPair!.privateExponent,
        peerPublicBytes: gABytes,
        gABytes: gABytes,
        callId: updated.id,
      );
      _activeKeyMaterialByCallId[updated.id] = material;

      if (updated.keyFingerprint != null &&
          updated.keyFingerprint != material.keyFingerprint) {
        await _abortForSecurityFailure(
          updated,
          'Security verification failed: key fingerprint mismatch',
        );
        return;
      }

      _debugCollector?.updateE2eState(
        dhStage: 'verified',
        keyFingerprint: material.keyFingerprint,
        emojiCount: material.emojiFingerprint.length,
        isE2eVerified: true,
      );
      _debugCollector?.recordEvent('dh_verified', {
        'key_fingerprint': material.keyFingerprint,
        'emoji_count': material.emojiFingerprint.length,
      });

      if (_disposed) return;
      state = state.copyWith(
        session: updated,
        emojiFingerprint: material.emojiFingerprint,
        keyFingerprint: material.keyFingerprint,
        isE2eVerified: true,
      );

      await _joinRtcWithMaterial(updated, material);
    } catch (e) {
      await _abortForSecurityFailure(updated, 'Callee DH verification failed: $e');
    }
  }

  Future<void> _abortForSecurityFailure(
    CallSession session,
    String reasonMessage,
  ) async {
    _debugCollector?.updateE2eState(
      dhStage: 'mitm_aborted',
      isE2eVerified: false,
    );
    _debugCollector?.recordEvent('mitm_abort', {'reason': reasonMessage});
    _debugCollector?.recordError(reasonMessage);
    if (!_disposed) {
      state = state.copyWith(
        isE2eVerified: false,
        errorMessage: reasonMessage,
      );
    }
    await endCall(reason: CallDiscardReason.disconnect);
  }
}
