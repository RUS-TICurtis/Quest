import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest/core/services/desktop_permission_helper.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/camera_toolbar.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/camera_top_bar.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/camera_viewfinder.dart';
import 'package:quest/features/interaction/create/presentation/widgets/sheets/create_media_picker_sheet.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/nimble_post_canvas.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/upload_status_pill.dart';

part 'parts/create_camera_part.dart';
part 'parts/create_camera_gestures_part.dart';

class CreateScreen extends ConsumerStatefulWidget {
  const CreateScreen({super.key});

  @override
  ConsumerState<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends ConsumerState<CreateScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  void _updateState(VoidCallback fn) => setState(fn);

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
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (_cameraController != null || _isCameraInitialized) {
        _disposeCamera();
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_selectedOptionIndex != 0 &&
          !_isCameraInitialized &&
          !_isInitializingCamera) {
        if (_cameraPermissionDenied) {
          // Only re-init on resume if the user actually granted camera access
          // (e.g. after returning from system App Settings).
          if (!kIsWeb && !DesktopPermissionHelper.isDesktop) {
            Permission.camera.isGranted.then((granted) {
              if (granted &&
                  mounted &&
                  _selectedOptionIndex != 0 &&
                  !_isCameraInitialized &&
                  !_isInitializingCamera) {
                _cameraPermissionDenied = false;
                _cameraPermissionPermanentlyDenied = false;
                _initCameraWithIndex(_selectedCameraIndex);
              }
            });
          }
          return;
        }
        _initCameraWithIndex(_selectedCameraIndex);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeCamera();
    _textController.dispose();
    super.dispose();
  }

  // Modes: Post (Text/Story), Photo, Short (15s/60s), Video (Long)
  int _selectedOptionIndex = 2; // Default to Short (like screenshot)
  final List<String> _options = ['Post', 'Photo', 'Short', 'Video'];
  final GlobalKey<NavigatorState> _postEditorNavigatorKey =
      GlobalKey<NavigatorState>();

  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  int _selectedCameraIndex = 0;
  bool _isCameraInitialized = false;
  bool _isInitializingCamera = false;
  bool _isRecording = false;
  bool _cameraPermissionDenied = false;
  bool _cameraPermissionPermanentlyDenied = false;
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

  // Right toolbar expanded
  bool _isToolbarExpanded = false;
  bool _isPostTextEditing = false;

  // Tap-to-focus, exposure & pinch-to-zoom state
  double _minZoom = 1.0, _maxZoom = 1.0, _currentZoom = 1.0, _baseScale = 1.0;
  double _minExposureOffset = -2.0, _maxExposureOffset = 2.0, _currentExposureOffset = 0.0;
  Offset? _focusPoint;
  bool _showFocusReticle = false, _showZoomBadge = false;
  Timer? _focusTimer, _zoomBadgeTimer;

  // Aspect Ratio selection: 4:5 (default), 9:16, 1:1, Full
  int _selectedAspectRatioIndex = 0; // Default to 4:5 ratio as requested
  static const List<({String label, double? ratio})> _aspectRatios = [
    (label: '4:5', ratio: 4.0 / 5.0),
    (label: '9:16', ratio: 9.0 / 16.0),
    (label: '1:1', ratio: 1.0),
    (label: 'Full', ratio: null),
  ];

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
      resizeToAvoidBottomInset: false,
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
            ),

          // 3b. Non-blocking floating background upload status pill
          if (!isTextMode)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 52,
              left: 16,
              right: 16,
              child: const UploadStatusPill(),
            ),

          // 4. Right Side Vertical Floating Toolbar (or Flip Camera button while recording)
          if (!isTextMode && _isCameraInitialized && !_isRecording)
            Positioned(
              right: 14,
              top: 100,
              child: CameraToolbar(
                onSwitchCamera: _switchCamera,
                canFlipCamera: !DesktopPermissionHelper.isDesktop &&
                    (_cameras?.length ?? 0) > 1,
                supportsHardwareControls: !DesktopPermissionHelper.isDesktop,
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
            )
          else if (!isTextMode &&
              _isCameraInitialized &&
              _isRecording &&
              !DesktopPermissionHelper.isDesktop &&
              (_cameras?.length ?? 0) > 1)
            Positioned(
              right: 14,
              top: 100,
              child: GestureDetector(
                onTap: _switchCamera,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: const Icon(
                    LucideIcons.refreshCw,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),

          // 5. Capture modes stay pinned at the bottom row and hide while typing.
          if (!_isPostTextEditing && MediaQuery.viewInsetsOf(context).bottom == 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 8,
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
      isPermanentlyDenied: _cameraPermissionPermanentlyDenied,
      onOpenSettings: () async {
        HapticFeedback.lightImpact();
        await openAppSettings();
      },
      onRetryCamera: () {
        _cameraPermissionDenied = false;
        _cameraPermissionPermanentlyDenied = false;
        _initCameraWithIndex(
          _selectedCameraIndex,
          forcePrompt: true,
        );
      },
      onOpenGallery: _pickFromGallery,
      targetRatio: _aspectRatios[_selectedAspectRatioIndex].ratio,
      showFocusReticle: _showFocusReticle,
      focusPoint: _focusPoint,
      normalizedExposure: _normalizedExposure,
      showZoomBadge: _showZoomBadge,
      currentZoom: _currentZoom,
      onTapUp: _onViewfinderTap,
      onDoubleTap: (!DesktopPermissionHelper.isDesktop && (_cameras?.length ?? 0) > 1)
          ? _switchCamera
          : null,
      onScaleStart: _onScaleStart,
      onScaleUpdate: _onScaleUpdate,
    );
  }

  Widget _buildTextMode() {
    return NimblePostCanvas(
      navigatorKey: _postEditorNavigatorKey,
      onClose: _handleDismiss,
      onTextEditingChanged: (editing) {
        if (mounted && _isPostTextEditing != editing) {
          setState(() => _isPostTextEditing = editing);
        }
      },
    );
  }
}
