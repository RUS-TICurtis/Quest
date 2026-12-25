import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Result of recording a Telegram-style 1:1 circular Round Video Note.
class RoundVideoResult {
  final String filePath;
  final int durationSeconds;

  const RoundVideoResult({
    required this.filePath,
    required this.durationSeconds,
  });
}

/// Centered Telegram-style circular (`ClipOval`) camera capture dialog for
/// recording 1:1 Round Video Notes (up to 60s) with camera flip, live perimeter
/// progress ring, discard, and send controls.
class RoundVideoCaptureOverlay extends StatefulWidget {
  const RoundVideoCaptureOverlay({super.key});

  static Future<RoundVideoResult?> show(BuildContext context) {
    if (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Round video notes are supported on Android and iOS.'),
        ),
      );
      return Future.value(null);
    }

    return showGeneralDialog<RoundVideoResult>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Round Video Note',
      barrierColor: Colors.black.withValues(alpha: 0.78),
      pageBuilder: (_, _, _) => const RoundVideoCaptureOverlay(),
    );
  }

  @override
  State<RoundVideoCaptureOverlay> createState() =>
      _RoundVideoCaptureOverlayState();
}

class _RoundVideoCaptureOverlayState extends State<RoundVideoCaptureOverlay>
    with WidgetsBindingObserver {
  static const int _maxSeconds = 60;

  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;
  CameraController? _controller;
  bool _initialized = false;
  bool _isRecording = false;
  bool _isStopping = false;
  String? _error;
  int _elapsedSeconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_discard());
    }
  }

  Future<void> _initCamera() async {
    try {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final cam = await Permission.camera.request();
        if (!cam.isGranted) {
          if (mounted) {
            setState(() {
              _error = cam.isPermanentlyDenied
                  ? 'Camera permission is disabled in device settings.'
                  : 'Allow camera access to record video notes.';
            });
          }
          return;
        }
        final mic = await Permission.microphone.request();
        if (!mic.isGranted) {
          if (mounted) {
            setState(() {
              _error = mic.isPermanentlyDenied
                  ? 'Microphone permission is disabled in device settings.'
                  : 'Allow microphone access to record video notes.';
            });
          }
          return;
        }
      }

      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) setState(() => _error = 'No camera available');
        return;
      }
      // Prefer front-facing camera for round video notes
      final frontIdx = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      _cameraIndex = frontIdx != -1 ? frontIdx : 0;
      await _bindController(_cameraIndex);
      if (mounted && _initialized) {
        await _startRecording();
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Camera unavailable');
    }
  }

  Future<void> _bindController(int idx) async {
    final old = _controller;
    _controller = null;
    if (mounted && _initialized) {
      setState(() => _initialized = false);
    } else {
      _initialized = false;
    }
    await old?.dispose();
    final ctrl = CameraController(
      _cameras[idx],
      ResolutionPreset.medium,
      enableAudio: true,
    );
    await ctrl.initialize();
    if (!mounted) {
      await ctrl.dispose();
      return;
    }
    _controller = ctrl;
    setState(() => _initialized = true);
  }

  Future<void> _startRecording() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _isRecording) return;
    try {
      await ctrl.startVideoRecording();
      HapticFeedback.mediumImpact();
      setState(() => _isRecording = true);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _elapsedSeconds++);
        if (_elapsedSeconds >= _maxSeconds) {
          _stopAndSend();
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to start recording');
    }
  }

  Future<void> _flipCamera() async {
    if (_cameras.length < 2) return;
    HapticFeedback.selectionClick();
    final nextIndex = (_cameraIndex + 1) % _cameras.length;
    if (_isRecording && _controller != null) {
      try {
        await _controller!.setDescription(_cameras[nextIndex]);
        _cameraIndex = nextIndex;
      } catch (e) {
        debugPrint('[RoundVideoCaptureOverlay] Mid-recording flip failed: $e');
      }
      return;
    }
    _cameraIndex = nextIndex;
    await _bindController(_cameraIndex);
  }

  Future<void> _discard() async {
    if (_isStopping) return;
    _isStopping = true;
    _timer?.cancel();
    HapticFeedback.lightImpact();
    try {
      if (_controller != null && _controller!.value.isRecordingVideo) {
        final file = await _controller!.stopVideoRecording();
        if (!kIsWeb && file.path.isNotEmpty) {
          final f = File(file.path);
          if (await f.exists()) await f.delete();
        }
      }
    } catch (_) {}
    if (mounted) Navigator.of(context).pop(null);
  }

  Future<void> _stopAndSend() async {
    if (_isStopping) return;
    _isStopping = true;
    _timer?.cancel();
    HapticFeedback.mediumImpact();
    try {
      if (_controller != null && _controller!.value.isRecordingVideo) {
        final file = await _controller!.stopVideoRecording();
        if (mounted) {
          Navigator.of(context).pop(
            RoundVideoResult(
              filePath: file.path,
              durationSeconds: _elapsedSeconds < 1 ? 1 : _elapsedSeconds,
            ),
          );
          return;
        }
      }
    } catch (_) {}
    if (mounted) Navigator.of(context).pop(null);
  }

  String _formatTime(int sec) {
    final m = sec ~/ 60;
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    final old = _controller;
    _controller = null;
    old?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final progress = (_elapsedSeconds / _maxSeconds).clamp(0.0, 1.0);

    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(),
            // Circular 1:1 camera viewfinder with perimeter progress ring
            SizedBox(
              width: 260,
              height: 260,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 260,
                    height: 260,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 4.5,
                      backgroundColor: Colors.white24,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        colors.questBlue,
                      ),
                    ),
                  ),
                  ClipOval(
                    child: SizedBox(
                      width: 244,
                      height: 244,
                      child: _error != null
                          ? ColoredBox(
                              color: Colors.black87,
                              child: Center(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(color: Colors.white70),
                                ),
                              ),
                            )
                          : _initialized && _controller != null
                              ? FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width: _controller!
                                            .value.previewSize?.height ??
                                        244,
                                    height: _controller!
                                            .value.previewSize?.width ??
                                        244,
                                    child: CameraPreview(_controller!),
                                  ),
                                )
                              : const ColoredBox(
                                  color: Colors.black,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            // Live duration pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.fiber_manual_record,
                    color: Colors.redAccent,
                    size: 12,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _formatTime(_elapsedSeconds),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            // Bottom action row: Discard | Flip | Send
            Padding(
              padding: const EdgeInsets.only(bottom: 32, left: 32, right: 32),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Delete',
                    iconSize: 28,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white12,
                      padding: const EdgeInsets.all(14),
                    ),
                    icon: const Icon(LucideIcons.trash2, color: Colors.redAccent),
                    onPressed: _discard,
                  ),
                  if (_cameras.length > 1)
                    IconButton(
                      iconSize: 24,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white12,
                        padding: const EdgeInsets.all(14),
                      ),
                      icon: const Icon(
                        LucideIcons.refreshCw,
                        color: Colors.white70,
                      ),
                      onPressed: _flipCamera,
                    ),
                  IconButton(
                    iconSize: 26,
                    style: IconButton.styleFrom(
                      backgroundColor: colors.questBlue,
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: const Icon(LucideIcons.send, color: Colors.white),
                    onPressed: _stopAndSend,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
