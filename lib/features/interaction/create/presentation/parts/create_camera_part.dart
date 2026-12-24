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
          _cameraErrorMessage =
              'Camera access was not allowed on desktop. Click Try Again to grant access, or pick a photo/video from your computer.';
        });
        return;
      }
    }

    if (!mounted) return;
    _updateState(() {
      _cameraErrorMessage = null;
    });
    try {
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
          enableAudio: !kIsWeb,
        );
        await controller.initialize();
      } catch (firstErr) {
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
        _currentZoom = _minZoom;
      } catch (_) {}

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
          _cameraErrorMessage =
              'Camera access was denied. Please enable camera permissions in settings.';
        } else if (e.code == 'AudioAccessDenied') {
          _cameraErrorMessage =
              'Microphone access was denied. Please enable microphone permissions in settings.';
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

  void _cycleZoomPreset() async {
    if (!_isCameraInitialized || _cameraController == null) return;
    HapticFeedback.selectionClick();

    double nextZoom;
    if (_currentZoom < 1.0) {
      nextZoom = 1.0;
    } else if (_currentZoom >= 1.0 && _currentZoom < 2.0 && _maxZoom >= 2.0) {
      nextZoom = 2.0;
    } else if (_minZoom <= 0.6 && _currentZoom >= 2.0) {
      nextZoom = 0.5;
    } else {
      nextZoom = 1.0;
    }

    final target = nextZoom.clamp(_minZoom, _maxZoom);
    _updateState(() {
      _currentZoom = target;
      _showZoomBadge = true;
    });

    try {
      await _cameraController!.setZoomLevel(target);
    } catch (_) {}

    _zoomBadgeTimer?.cancel();
    _zoomBadgeTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) _updateState(() => _showZoomBadge = false);
    });
  }

  void _onViewfinderTap(TapDownDetails details, BoxConstraints constraints) {
    if (_cameraController == null || !_isCameraInitialized) return;
    final offset = details.localPosition;
    final point = Offset(
      (offset.dx / constraints.maxWidth).clamp(0.0, 1.0),
      (offset.dy / constraints.maxHeight).clamp(0.0, 1.0),
    );
    _cameraController?.setFocusPoint(point);
    _cameraController?.setExposurePoint(point);
    _updateState(() {
      _focusPoint = offset;
      _showFocusReticle = true;
    });
    _focusTimer?.cancel();
    _focusTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) _updateState(() => _showFocusReticle = false);
    });
  }

  void _onScaleStart(ScaleStartDetails details) {
    _baseScale = _currentZoom;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_cameraController == null || !_isCameraInitialized) return;
    final newZoom = (_baseScale * details.scale).clamp(_minZoom, _maxZoom);
    if (newZoom != _currentZoom) {
      _currentZoom = newZoom;
      _cameraController?.setZoomLevel(newZoom);
      _updateState(() => _showZoomBadge = true);
      _zoomBadgeTimer?.cancel();
      _zoomBadgeTimer = Timer(const Duration(seconds: 1), () {
        if (mounted) _updateState(() => _showZoomBadge = false);
      });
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
