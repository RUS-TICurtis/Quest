import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:camera/camera.dart';
import 'package:quest/core/services/desktop_permission_helper.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/camera_toolbar.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/camera_top_bar.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/camera_viewfinder.dart';
import 'package:quest/features/interaction/create/presentation/widgets/sheets/create_media_picker_sheet.dart';
import 'package:quest/features/interaction/create/presentation/widgets/sheets/sound_picker_sheet.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/nimble_post_canvas.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/upload_status_pill.dart';

class CreateScreen extends ConsumerStatefulWidget {
  const CreateScreen({super.key});

  @override
  ConsumerState<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends ConsumerState<CreateScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  // Modes: Post (Text/Story), Photo, Short (15s/60s), Video (Long)
  int _selectedOptionIndex = 2; // Default to Short (like screenshot)
  final List<String> _options = ['Post', 'Photo', 'Short', 'Video'];
  final GlobalKey<NavigatorState> _postEditorNavigatorKey =
      GlobalKey<NavigatorState>();

  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  int _selectedCameraIndex = 0;
  bool _isCameraInitialized = false;
  bool _isRecording = false;
  String? _cameraErrorMessage;

  // Flash state
  FlashMode _flashMode = FlashMode.off;

  // Video recording timer & limits
  Timer? _recordingTimer;
  int _recordingDurationSeconds = 0;
  int _maxRecordingSeconds = 15; // 15s or 60s (matches screenshot "15s")

  // Countdown timer (Off = 0, 3s, 10s)
  int _timerSeconds = 0;
  int _countdownRemaining = 0;
  bool _isCountingDown = false;
  Timer? _countdownTimer;

  // Sound selection
  String? _selectedSoundTitle;

  // Right toolbar expanded
  bool _isToolbarExpanded = false;

  // Tap-to-focus & pinch-to-zoom state
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _currentZoom = 1.0;
  double _baseScale = 1.0;
  Offset? _focusPoint;
  bool _showFocusReticle = false;
  Timer? _focusTimer;
  bool _showZoomBadge = false;
  Timer? _zoomBadgeTimer;

  // Aspect Ratio selection: 4:5 (default), 9:16, 1:1, Full
  int _selectedAspectRatioIndex = 0; // Default to 4:5 ratio as requested
  static const List<({String label, double? ratio})> _aspectRatios = [
    (label: '4:5', ratio: 4.0 / 5.0),
    (label: '9:16', ratio: 9.0 / 16.0),
    (label: '1:1', ratio: 1.0),
    (label: 'Full', ratio: null),
  ];

  void _cycleAspectRatio() {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedAspectRatioIndex =
          (_selectedAspectRatioIndex + 1) % _aspectRatios.length;
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Aspect ratio: ${_aspectRatios[_selectedAspectRatioIndex].label}'),
        duration: const Duration(milliseconds: 900),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // Text mode state
  final TextEditingController _textController = TextEditingController();
  int _selectedGradientIndex = 0;
  final List<List<Color>> _textGradients = [
    [const Color(0xFF2563EB), const Color(0xFF7C3AED)], // Quest Blue to Aurora Purple
    [const Color(0xFF0F172A), const Color(0xFF1E293B)], // Midnight Slate
    [const Color(0xFF7C3AED), const Color(0xFFDB2777)], // Aurora to Magenta
    [const Color(0xFF059669), const Color(0xFF0D9488)], // Emerald to Teal
    [const Color(0xFFD97706), const Color(0xFFDC2626)], // Amber to Crimson
  ];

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initCameraWithIndex(0);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final CameraController? cameraController = _cameraController;
    if (cameraController == null || !cameraController.value.isInitialized) {
      return;
    }
    if (state == AppLifecycleState.inactive) {
      cameraController.dispose();
      _isCameraInitialized = false;
    } else if (state == AppLifecycleState.resumed) {
      _initCameraWithIndex(_selectedCameraIndex);
    }
  }

  Future<void> _initCameraWithIndex(
    int cameraIndex, {
    bool forcePrompt = false,
  }) async {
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
        setState(() {
          _isCameraInitialized = false;
          _cameraErrorMessage =
              'Camera access was not allowed on desktop. Click Try Again to grant access, or pick a photo/video from your computer.';
        });
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _cameraErrorMessage = null;
    });
    try {
      _cameras = await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isCameraInitialized = false;
          _cameraErrorMessage = DesktopPermissionHelper.isDesktop
              ? 'Camera permission granted — no webcam detected on this device. Pick a photo or video from your computer, or switch to Post.'
              : 'No camera detected on this device.';
        });
        return;
      }

      final targetIndex = (cameraIndex < _cameras!.length) ? cameraIndex : 0;
      _selectedCameraIndex = targetIndex;

      // Dispose existing controller if reinitializing
      await _cameraController?.dispose();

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

      setState(() {
        _isCameraInitialized = true;
        _cameraErrorMessage = null;
      });
    } on CameraException catch (e) {
      debugPrint('CameraException: ${e.code} - ${e.description}');
      if (!mounted) return;
      setState(() {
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
      setState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage =
            'Camera permission granted — live desktop webcam capture is unavailable here. Pick a photo or video from your computer, or switch to Post.';
      });
    } catch (e) {
      debugPrint('Error initializing camera: $e');
      if (!mounted) return;
      setState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage = 'Unable to initialize camera ($e).';
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_isRecording) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Stop recording before flipping the camera.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }
    if (_cameras == null || _cameras!.length < 2) return;
    HapticFeedback.lightImpact();
    final nextIndex = (_selectedCameraIndex + 1) % _cameras!.length;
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
      setState(() {
        _flashMode = nextMode;
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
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
    setState(() {
      _currentZoom = target;
      _showZoomBadge = true;
    });

    try {
      await _cameraController!.setZoomLevel(target);
    } catch (_) {}

    _zoomBadgeTimer?.cancel();
    _zoomBadgeTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _showZoomBadge = false);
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
    setState(() {
      _focusPoint = offset;
      _showFocusReticle = true;
    });
    _focusTimer?.cancel();
    _focusTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _showFocusReticle = false);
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
      setState(() => _showZoomBadge = true);
      _zoomBadgeTimer?.cancel();
      _zoomBadgeTimer = Timer(const Duration(seconds: 1), () {
        if (mounted) setState(() => _showZoomBadge = false);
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
    _cameraController?.dispose();
    _cameraController = null;
    _isCameraInitialized = false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeCamera();
    _textController.dispose();
    super.dispose();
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
        aspectRatio: _aspectRatios[_selectedAspectRatioIndex].ratio,
        aspectRatioLabel: _aspectRatios[_selectedAspectRatioIndex].label,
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
    setState(() {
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
    setState(() {
      _maxRecordingSeconds = options[nextIdx];
    });
  }

  void _cycleTimer() {
    HapticFeedback.selectionClick();
    setState(() {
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
    setState(() {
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
      setState(() {
        _countdownRemaining--;
      });
      HapticFeedback.mediumImpact();

      if (_countdownRemaining <= 0) {
        timer.cancel();
        setState(() {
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
      setState(() {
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
      setState(() {
        _isRecording = true;
      });
      _startRecordingTimer();
      HapticFeedback.heavyImpact();
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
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
      setState(() => _isRecording = false);
      if (!mounted) return;
      _disposeCamera();

      final payload = CreateSubmissionPayload(
        mediaType: CreateMediaType.video,
        mediaPath: file.path,
        aspectRatio: _aspectRatios[_selectedAspectRatioIndex].ratio,
        aspectRatioLabel: _aspectRatios[_selectedAspectRatioIndex].label,
      );

      await context.push('/edit-media', extra: payload);
      if (mounted && _selectedOptionIndex != 0) {
        _initCameraWithIndex(_selectedCameraIndex);
      }
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage =
            'Camera permission granted — live desktop webcam capture is unavailable here. Pick a photo or video from your computer, or switch to Post.';
      });
    } catch (e) {
      debugPrint('Error stopping video recording: $e');
      _showError('Failed to save recorded video: $e');
      setState(() => _isRecording = false);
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
        aspectRatio: _aspectRatios[_selectedAspectRatioIndex].ratio,
        aspectRatioLabel: _aspectRatios[_selectedAspectRatioIndex].label,
      );

      await context.push('/edit-media', extra: payload);
      if (mounted && _selectedOptionIndex != 0) {
        _initCameraWithIndex(_selectedCameraIndex);
      }
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _isCameraInitialized = false;
        _cameraErrorMessage =
            'Camera permission granted — live desktop webcam capture is unavailable here. Pick a photo or video from your computer, or switch to Post.';
      });
    } catch (e) {
      debugPrint('Error taking picture: $e');
      _showError('Failed to capture photo: $e');
    }
  }

  void _submitTextExperience() {
    final text = _textController.text.trim();
    if (text.isEmpty) {
      _showError('Please write your experience thoughts before continuing.');
      return;
    }
    HapticFeedback.lightImpact();

    final payload = CreateSubmissionPayload(
      mediaType: CreateMediaType.text,
      textContent: text,
      textBackgroundColor: _textGradients[_selectedGradientIndex].first,
      aspectRatio: _aspectRatios[_selectedAspectRatioIndex].ratio,
      aspectRatioLabel: _aspectRatios[_selectedAspectRatioIndex].label,
    );

    context.push('/share-experience', extra: payload);
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _handleDismiss() {
    HapticFeedback.lightImpact();
    _disposeCamera();
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/home');
      }
    }
  }

  void _handleSystemBack() {
    final postNavigator = _postEditorNavigatorKey.currentState;
    if (_selectedOptionIndex == 0 && postNavigator?.canPop() == true) {
      postNavigator!.pop();
      return;
    }
    _handleDismiss();
  }

  void _showSoundPickerSheet() {
    SoundPickerSheet.show(
      context: context,
      selectedSoundTitle: _selectedSoundTitle,
      onSelectSound: (val) => setState(() => _selectedSoundTitle = val),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTextMode = _selectedOptionIndex == 0;
    final isVlogMode = _selectedOptionIndex == 2 || _selectedOptionIndex == 3;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleSystemBack();
      },
      child: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Edge-to-Edge Viewfinder or Text Canvas
          Positioned.fill(
            child: isTextMode ? _buildTextMode() : _buildCameraMode(),
          ),

          // 2. Large Countdown Overlay in Viewfinder Center
          if (_isCountingDown)
            Center(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(_countdownRemaining),
                tween: Tween(begin: 1.5, end: 1.0),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutBack,
                builder: (context, scale, child) {
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.gold, width: 2),
                      ),
                      child: Center(
                        child: Text(
                          '$_countdownRemaining',
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 54,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

          // 3. Top Navigation Bar
          if (!isTextMode)
            CameraTopBar(
              onDismiss: _handleDismiss,
              isRecording: _isRecording,
              recordingText:
                  _maxRecordingSeconds > 0
                      ? 'REC ${_formatDuration(_recordingDurationSeconds)} / ${_formatDuration(_maxRecordingSeconds)}'
                      : 'REC ${_formatDuration(_recordingDurationSeconds)}',
              selectedSoundTitle: _selectedSoundTitle,
              onShowSoundPicker: _showSoundPickerSheet,
            ),

          // 3b. Non-blocking floating background upload status pill
          if (!isTextMode)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 52,
              left: 16,
              right: 16,
              child: const UploadStatusPill(),
            ),

          // 4. Right Side Vertical Floating Toolbar
          if (!isTextMode && _isCameraInitialized && !_isRecording)
            Positioned(
              right: 14,
              top: 100,
              child: CameraToolbar(
                onSwitchCamera: _switchCamera,
                timerSeconds: _timerSeconds,
                onCycleTimer: _cycleTimer,
                maxRecordingSeconds: _maxRecordingSeconds,
                onToggleDuration: _toggleDuration,
                aspectRatioLabel: _aspectRatios[_selectedAspectRatioIndex].label,
                isAspectRatioDefault: _aspectRatios[_selectedAspectRatioIndex].label == "4:5",
                onCycleAspectRatio: _cycleAspectRatio,
                currentZoom: _currentZoom,
                onCycleZoom: _cycleZoomPreset,
                isToolbarExpanded: _isToolbarExpanded,
                onToggleToolbarExpanded: () {
                  HapticFeedback.selectionClick();
                  setState(() => _isToolbarExpanded = !_isToolbarExpanded);
                },
                flashMode: _flashMode,
                onToggleFlash: _toggleFlash,
              ),
            ),

          // 5. Capture modes stay available in the post editor; capture controls do not.
          Positioned(
            left: 0,
            right: 0,
            bottom: isTextMode ? 72 : 8,
            child: SafeArea(
              top: false,
              child: Builder(
              builder: (context) {
                // Determine differentiated shutter color by capture mode
                final Color shutterColor;
                if (_isRecording) {
                  shutterColor = AppColors.crimson;
                } else if (_selectedOptionIndex == 1) {
                  // Photo: Crisp Pure White
                  shutterColor = Colors.white;
                } else if (_selectedOptionIndex == 2) {
                  // Short: Vibrant Sunset Coral
                  shutterColor = const Color(0xFFFF5E3A);
                } else if (_selectedOptionIndex == 3) {
                  // Video: Deep Crimson
                  shutterColor = const Color(0xFFEF4444);
                } else {
                  // Post (Text): Quest Blue
                  shutterColor = context.colors.questBlue;
                }

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Mode Selector Bar (Post | Photo | Short | Video) above Shutter Row
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.15),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(_options.length, (index) {
                          final isSelected = index == _selectedOptionIndex;
                          return GestureDetector(
                            onTap: () => _onOptionSelected(index),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.white.withValues(alpha: 0.22)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Text(
                                _options[index],
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white60,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  fontSize: 13,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                    if (!isTextMode) const SizedBox(height: 14),
                    // Strictly Centered Shutter Row: [Gallery 72px] --- [Shutter Button Expanded] --- [Flip/Balance 72px]
                    if (!isTextMode)
                      Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        children: [
                          // Left Column (72px fixed width for exact symmetry)
                          Container(
                            width: 72,
                            alignment: Alignment.centerLeft,
                            child: !isTextMode
                                ? GestureDetector(
                                    onTap: _pickFromGallery,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.5),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                              color: Colors.white.withValues(alpha: 0.6),
                                              width: 1.5,
                                            ),
                                          ),
                                          child: const Icon(
                                            LucideIcons.images,
                                            color: Colors.white,
                                            size: 22,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        const Text(
                                          'Add',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : GestureDetector(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _selectedGradientIndex =
                                            (_selectedGradientIndex + 1) %
                                                _textGradients.length;
                                      });
                                    },
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          colors: _textGradients[_selectedGradientIndex],
                                        ),
                                        border: Border.all(color: Colors.white, width: 2),
                                      ),
                                      child: const Icon(
                                        LucideIcons.palette,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                          ),

                          // Center Column: Mathematically Centered Shutter Button
                          Expanded(
                            child: Center(
                              child: GestureDetector(
                                onTap: _handleShutterTap,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    // Outer ring with recording progress & differentiated mode color
                                    SizedBox(
                                      width: 82,
                                      height: 82,
                                      child: CircularProgressIndicator(
                                        value: isVlogMode && _isRecording
                                            ? _recordingDurationSeconds /
                                                _maxRecordingSeconds
                                            : 1.0,
                                        strokeWidth: 4,
                                        valueColor: AlwaysStoppedAnimation<Color>(
                                          _isRecording ? AppColors.crimson : shutterColor,
                                        ),
                                        backgroundColor:
                                            Colors.white.withValues(alpha: 0.25),
                                      ),
                                    ),

                                    // Inner Trigger
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 200),
                                      curve: Curves.easeOutCubic,
                                      width: _isRecording ? 36 : 64,
                                      height: _isRecording ? 36 : 64,
                                      decoration: BoxDecoration(
                                        color: _isRecording
                                            ? AppColors.crimson
                                            : shutterColor,
                                        borderRadius: BorderRadius.circular(
                                          _isRecording ? 10 : 32,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: shutterColor.withValues(alpha: 0.35),
                                            blurRadius: 10,
                                            spreadRadius: 1,
                                          ),
                                        ],
                                      ),
                                      child: isTextMode
                                          ? const Icon(
                                              LucideIcons.arrowRight,
                                              color: Colors.white,
                                              size: 28,
                                            )
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Right Column (72px fixed width for exact symmetry - sparkles removed)
                          Container(
                            width: 72,
                            alignment: Alignment.centerRight,
                            child: !isTextMode
                                ? GestureDetector(
                                    onTap: _switchCamera,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.4),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white.withValues(alpha: 0.3),
                                              width: 1,
                                            ),
                                          ),
                                          child: const Icon(
                                            LucideIcons.refreshCw,
                                            color: Colors.white,
                                            size: 22,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        const Text(
                                          'Flip',
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildCameraMode() {
    return CameraViewfinder(
      cameraErrorMessage: _cameraErrorMessage,
      isCameraInitialized: _isCameraInitialized,
      cameraController: _cameraController,
      onRetryCamera: () {
        _initCameraWithIndex(
          _selectedCameraIndex,
          forcePrompt: DesktopPermissionHelper.isDesktop,
        );
      },
      onOpenGallery: _pickFromGallery,
      targetRatio: _aspectRatios[_selectedAspectRatioIndex].ratio,
      showFocusReticle: _showFocusReticle,
      focusPoint: _focusPoint,
      showZoomBadge: _showZoomBadge,
      currentZoom: _currentZoom,
      onTapDown: _onViewfinderTap,
      onScaleStart: _onScaleStart,
      onScaleUpdate: _onScaleUpdate,
    );
  }

  Widget _buildTextMode() {
    return NimblePostCanvas(
      navigatorKey: _postEditorNavigatorKey,
      onClose: _handleDismiss,
    );
  }
}
