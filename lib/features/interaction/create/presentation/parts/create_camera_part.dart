part of '../create_screen.dart';

extension _CreateCameraPart on _CreateScreenState {
  void _cycleAspectRatio() {
    HapticFeedback.selectionClick();
    _updateState(() {
      _selectedAspectRatioIndex =
          (_selectedAspectRatioIndex + 1) % _CreateScreenState._aspectRatios.length;
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Aspect ratio: ${_CreateScreenState._aspectRatios[_selectedAspectRatioIndex].label}'),
        duration: const Duration(milliseconds: 900),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.colors.crimson,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _initCameraWithIndex(
    int cameraIndex, {
    bool forcePrompt = false,
  }) async {
    if (_isInitializingCamera) return;
    _isInitializingCamera = true;
    try {
    if (DesktopPermissionHelper.isDesktop) {
      final granted = await DesktopPermissionHelper.requestPermission(
        context,
        type: DesktopPermissionType.camera,
        fallbackLabel: 'Open Gallery',
        onFallbackAction: _pickFromGallery,
        forcePrompt: forcePrompt,
      );
      if (!mounted) return;
      if (!granted) {
        _updateState(() {
          _isCameraInitialized = false;
          _cameraPermissionDenied = true;
          _cameraErrorMessage =
              'Allow camera access to take photos and videos, or pick from your files.';
        });
        return;
      }
    } else if (!kIsWeb) {
      var camStatus = await Permission.camera.status;
      if (!camStatus.isGranted) {
        final requested = await Permission.camera.request();
        camStatus = requested;

        if (!mounted) return;
        if (!camStatus.isGranted) {
          final isPermanent =
              camStatus.isPermanentlyDenied || camStatus.isRestricted;
          _updateState(() {
            _isCameraInitialized = false;
            _cameraPermissionDenied = true;
            _cameraPermissionPermanentlyDenied = isPermanent;
            _cameraErrorMessage = isPermanent
                ? 'Camera access is turned off in system settings.'
                : 'Allow camera access to take photos and videos.';
          });
          return;
        }
      }
      _cameraPermissionDenied = false;
      _cameraPermissionPermanentlyDenied = false;
    }

    if (!mounted) return;
    _updateState(() {
      _cameraErrorMessage = null;
    });
    try {
      bool enableAudio = !kIsWeb;
      if (!kIsWeb && !DesktopPermissionHelper.isDesktop) {
        var micStatus = await Permission.microphone.status;
        if (!micStatus.isGranted) {
          micStatus = await Permission.microphone.request();
        }
        enableAudio = micStatus.isGranted;
      }

      _cameras = await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) {
        if (!mounted) return;
        _updateState(() {
          _isCameraInitialized = false;
          _cameraErrorMessage = DesktopPermissionHelper.isDesktop
              ? 'Camera permission granted — no webcam detected on this device. Pick a photo or video from your computer, or switch to Post.'
              : 'No camera detected on this device.';
        });
        return;
      }

      final targetIndex = (cameraIndex < _cameras!.length) ? cameraIndex : 0;
      _selectedCameraIndex = targetIndex;

      // Detach & mark uninitialized BEFORE disposing so CameraPreview never paints a disposed controller
      final oldController = _cameraController;
      _cameraController = null;
      if (_isCameraInitialized && mounted) {
        _updateState(() => _isCameraInitialized = false);
      } else {
        _isCameraInitialized = false;
      }
      await oldController?.dispose();

      CameraController? controller;
      try {
        controller = CameraController(
          _cameras![_selectedCameraIndex],
          ResolutionPreset.high,
          enableAudio: enableAudio,
        );
        await controller.initialize();
      } catch (firstErr) {
        // Never retry camera init on permission denials — that causes an OS loop.
        if (firstErr is CameraException &&
            (firstErr.code == 'CameraAccessDenied' ||
                firstErr.code == 'CameraAccessDeniedWithoutPrompt' ||
                firstErr.code == 'CameraAccessRestricted')) {
          try {
            await controller?.dispose();
          } catch (_) {}
          rethrow;
        }
        debugPrint(
          '[CreateScreen] Primary camera init notice ($firstErr), attempting medium preset fallback…',
        );
        try {
          await controller?.dispose();
        } catch (_) {}
        controller = CameraController(
          _cameras![_selectedCameraIndex],
          ResolutionPreset.medium,
          enableAudio: false,
        );
        await controller.initialize();
      }

      if (!mounted) {
        controller.dispose();
        return;
      }

      _cameraController = controller;
      _flashMode = FlashMode.off;
      try {
        await controller.setFlashMode(_flashMode);
      } catch (_) {}

      try {
        _minZoom = await controller.getMinZoomLevel();
        _maxZoom = await controller.getMaxZoomLevel();
        if (_maxZoom > 8.0) _maxZoom = 8.0;
        _currentZoom = 1.0.clamp(_minZoom, _maxZoom);
      } catch (_) {}

      try {
        _minExposureOffset = await controller.getMinExposureOffset();
        _maxExposureOffset = await controller.getMaxExposureOffset();
        _currentExposureOffset = 0.0;
      } catch (_) {
        _minExposureOffset = -2.0;
        _maxExposureOffset = 2.0;
        _currentExposureOffset = 0.0;
      }

      _updateState(() {
        _isCameraInitialized = true;
        _cameraErrorMessage = null;
      });
    } on CameraException catch (e) {
      debugPrint('CameraException: ${e.code} - ${e.description}');
      if (!mounted) return;
      _updateState(() {
        _isCameraInitialized = false;
        if (e.code == 'CameraAccessDenied' ||
            e.code == 'CameraAccessDeniedWithoutPrompt' ||
            e.code == 'CameraAccessRestricted') {
          _cameraPermissionDenied = true;
          _cameraPermissionPermanentlyDenied =
              e.code == 'CameraAccessRestricted' ||
                  e.code == 'CameraAccessDeniedWithoutPrompt';
          _cameraErrorMessage = _cameraPermissionPermanentlyDenied
              ? 'Camera access is turned off in Settings. Open Settings to enable it.'
              : 'Allow camera access to take photos and videos.';
        } else if (e.code == 'AudioAccessDenied') {
          _cameraErrorMessage =
              'Allow microphone access to record videos with sound.';
        } else {
          _cameraErrorMessage = 'Camera error: ${e.description ?? e.code}';
        }
      });
    } on MissingPluginException {
      if (!mounted) return;
      _updateState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage =
            'Camera permission granted — live desktop webcam capture is unavailable here. Pick a photo or video from your computer, or switch to Post.';
      });
    } catch (e) {
      debugPrint('Error initializing camera: $e');
      if (!mounted) return;
      _updateState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage = 'Unable to initialize camera ($e).';
      });
    }
    } finally {
      _isInitializingCamera = false;
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras == null || _cameras!.length < 2) return;
    HapticFeedback.lightImpact();
    _focusTimer?.cancel();
    _showFocusReticle = false;
    _currentExposureOffset = 0.0;
    final nextIndex = (_selectedCameraIndex + 1) % _cameras!.length;
    if (_isRecording && _cameraController != null) {
      try {
        await _cameraController!.setDescription(_cameras![nextIndex]);
        if (mounted) {
          _updateState(() => _selectedCameraIndex = nextIndex);
        }
      } catch (e) {
        debugPrint('[CreateScreen] Mid-recording camera flip failed: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('This device does not support flipping while recording.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
      return;
    }
    await _initCameraWithIndex(nextIndex);
  }

  Future<void> _toggleFlash() async {
    if (!_isCameraInitialized || _cameraController == null) return;
    HapticFeedback.selectionClick();

    FlashMode nextMode;
    switch (_flashMode) {
      case FlashMode.off:
        nextMode = FlashMode.auto;
        break;
      case FlashMode.auto:
        nextMode = FlashMode.torch;
        break;
      case FlashMode.torch:
      case FlashMode.always:
        nextMode = FlashMode.off;
        break;
    }

    try {
      await _cameraController!.setFlashMode(nextMode);
      _updateState(() {
        _flashMode = nextMode;
      });
    } on MissingPluginException {
      if (!mounted) return;
      _updateState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage =
            'Camera permission granted — live desktop webcam capture is unavailable here. Pick a photo or video from your computer, or switch to Post.';
      });
    } catch (e) {
      debugPrint('Error changing flash mode: $e');
    }
  }

  void _disposeCamera() {
    _recordingTimer?.cancel();
    _recordingTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _focusTimer?.cancel();
    _focusTimer = null;
    _zoomBadgeTimer?.cancel();
    _zoomBadgeTimer = null;
    final old = _cameraController;
    _cameraController = null;
    _isCameraInitialized = false;
    _isRecording = false;
    if (old != null) {
      unawaited(() async {
        try {
          if (old.value.isRecordingVideo) {
            await old.stopVideoRecording();
          }
        } catch (_) {}
        try {
          await old.dispose();
        } catch (_) {}
      }());
    }
  }

  Future<void> _pickFromGallery() async {
    final picked = await CreateMediaPickerSheet.show(context);
    if (picked != null) {
      HapticFeedback.lightImpact();
      if (!mounted) return;
      _disposeCamera();

      final payload = CreateSubmissionPayload(
        mediaType:
            picked.isVideo ? CreateMediaType.video : CreateMediaType.image,
        mediaPath: picked.path,
        aspectRatio: _CreateScreenState._aspectRatios[_selectedAspectRatioIndex].ratio,
        aspectRatioLabel: _CreateScreenState._aspectRatios[_selectedAspectRatioIndex].label,
      );

      await context.push('/edit-media', extra: payload);
      if (mounted && _selectedOptionIndex != 0) {
        _initCameraWithIndex(_selectedCameraIndex);
      }
    }
  }

  void _onOptionSelected(int index) {
    HapticFeedback.selectionClick();
    if (index == 0) {
      // Post (Text) mode
      _disposeCamera();
    } else {
      // Camera based modes
      if (!_isCameraInitialized) {
        _initCameraWithIndex(_selectedCameraIndex);
      }
    }
    _updateState(() {
      _selectedOptionIndex = index;
      if (index == 2) {
        if (!const [15, 30, 45, 60].contains(_maxRecordingSeconds)) {
          _maxRecordingSeconds = 15;
        }
      } else if (index == 3) {
        _maxRecordingSeconds = 0; // Unlimited for Video mode
      }
    });
  }

  void _toggleDuration() {
    HapticFeedback.selectionClick();
    const options = [15, 30, 45, 60];
    final currentIdx = options.indexOf(_maxRecordingSeconds);
    final nextIdx = currentIdx == -1 ? 0 : (currentIdx + 1) % options.length;
    _updateState(() {
      _maxRecordingSeconds = options[nextIdx];
    });
  }

  void _cycleTimer() {
    HapticFeedback.selectionClick();
    _updateState(() {
      if (_timerSeconds == 0) {
        _timerSeconds = 3;
      } else if (_timerSeconds == 3) {
        _timerSeconds = 10;
      } else {
        _timerSeconds = 0;
      }
    });
  }

  void _handleShutterTap() {
    if (_selectedOptionIndex == 0) {
      _submitTextExperience();
      return;
    }

    if (_isRecording) {
      _stopVideoRecording();
      return;
    }

    if (_timerSeconds > 0) {
      _startCountdown(() {
        if (_selectedOptionIndex == 1) {
          _takePicture();
        } else {
          _startVideoRecording();
        }
      });
    } else {
      if (_selectedOptionIndex == 1) {
        _takePicture();
      } else {
        _startVideoRecording();
      }
    }
  }

  void _startCountdown(VoidCallback onComplete) {
    _updateState(() {
      _isCountingDown = true;
      _countdownRemaining = _timerSeconds;
    });
    HapticFeedback.heavyImpact();

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _updateState(() {
        _countdownRemaining--;
      });
      HapticFeedback.mediumImpact();

      if (_countdownRemaining <= 0) {
        timer.cancel();
        _updateState(() {
          _isCountingDown = false;
        });
        onComplete();
      }
    });
  }

  void _startRecordingTimer() {
    _recordingDurationSeconds = 0;
    _recordingTimer?.cancel();
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _updateState(() {
        _recordingDurationSeconds++;
      });
      if (_maxRecordingSeconds > 0 &&
          _recordingDurationSeconds >= _maxRecordingSeconds) {
        _stopVideoRecording();
      }
    });
  }

  Future<void> _startVideoRecording() async {
    if (!_isCameraInitialized || _cameraController == null) return;
    try {
      await _cameraController!.startVideoRecording();
      _updateState(() {
        _isRecording = true;
      });
      _startRecordingTimer();
      HapticFeedback.heavyImpact();
    } on MissingPluginException {
      if (!mounted) return;
      _updateState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage =
            'Camera permission granted — live desktop webcam capture is unavailable here. Pick a photo or video from your computer, or switch to Post.';
      });
    } catch (e) {
      debugPrint('Error starting video recording: $e');
      _showError('Failed to start recording: $e');
    }
  }

  Future<void> _stopVideoRecording() async {
    if (!_isCameraInitialized || _cameraController == null || !_isRecording) {
      return;
    }
    _recordingTimer?.cancel();
    _recordingTimer = null;
    HapticFeedback.heavyImpact();

    try {
      final file = await _cameraController!.stopVideoRecording();
      _updateState(() => _isRecording = false);
      if (!mounted) return;
      _disposeCamera();

      final payload = CreateSubmissionPayload(
        mediaType: CreateMediaType.video,
        mediaPath: file.path,
        aspectRatio: _CreateScreenState._aspectRatios[_selectedAspectRatioIndex].ratio,
        aspectRatioLabel: _CreateScreenState._aspectRatios[_selectedAspectRatioIndex].label,
      );

      await context.push('/edit-media', extra: payload);
      if (mounted && _selectedOptionIndex != 0) {
        _initCameraWithIndex(_selectedCameraIndex);
      }
    } on MissingPluginException {
      if (!mounted) return;
      _updateState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage =
            'Camera permission granted — live desktop webcam capture is unavailable here. Pick a photo or video from your computer, or switch to Post.';
      });
    } catch (e) {
      debugPrint('Error stopping video recording: $e');
      _showError('Failed to save recorded video: $e');
      _updateState(() => _isRecording = false);
    }
  }

  Future<void> _takePicture() async {
    if (!_isCameraInitialized || _cameraController == null) {
      _showError(_cameraErrorMessage ?? 'Camera is not ready.');
      return;
    }
    HapticFeedback.heavyImpact();
    try {
      final file = await _cameraController!.takePicture();
      if (!mounted) return;
      _disposeCamera();

      final payload = CreateSubmissionPayload(
        mediaType: CreateMediaType.image,
        mediaPath: file.path,
        aspectRatio: _CreateScreenState._aspectRatios[_selectedAspectRatioIndex].ratio,
        aspectRatioLabel: _CreateScreenState._aspectRatios[_selectedAspectRatioIndex].label,
      );

      await context.push('/edit-media', extra: payload);
      if (mounted && _selectedOptionIndex != 0) {
        _initCameraWithIndex(_selectedCameraIndex);
      }
    } on MissingPluginException {
      if (!mounted) return;
      _updateState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage =
            'Camera permission granted — live desktop webcam capture is unavailable here. Pick a photo or video from your computer, or switch to Post.';
      });
    } catch (e) {
      debugPrint('Error taking picture: $e');
      _showError('Failed to capture photo: $e');
    }
  }

}
