import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest/core/services/desktop_permission_helper.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

/// Modular WhatsApp/Telegram-style voice recording bar with:
/// - Live pulsing recording dot & tabular `0:00` timer (up to 5 minutes)
/// - Live mic-amplitude waveform bars
/// - Explicit Trash/Cancel button & circular Send button
class VoiceRecordBar extends StatefulWidget {
  final Color sendColor;
  final bool isLocked;
  final void Function(int durationSeconds, String filePath) onSend;
  final VoidCallback onCancel;
  final ValueChanged<String>? onError;

  const VoiceRecordBar({
    super.key,
    required this.sendColor,
    this.isLocked = false,
    required this.onSend,
    required this.onCancel,
    this.onError,
  });

  @override
  State<VoiceRecordBar> createState() => _VoiceRecordBarState();
}

class _VoiceRecordBarState extends State<VoiceRecordBar>
    with SingleTickerProviderStateMixin {
  static const int _maxDurationSeconds = 300; // 5 minutes
  static const int _barCount = 24;

  final AudioRecorder _recorder = AudioRecorder();
  late final AnimationController _pulseCtrl;

  Timer? _elapsedTimer;
  Timer? _ampTimer;
  int _elapsedSeconds = 0;
  String? _outputPath;
  bool _isStopping = false;
  bool _isPreviewing = false;
  VideoPlayerController? _previewController;
  bool _isPreviewPlaying = false;
  final List<double> _amplitudes = List<double>.filled(_barCount, 0.15);

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
    _beginRecording();
  }

  Future<void> _beginRecording() async {
    try {
      if (DesktopPermissionHelper.isDesktop) {
        if (!mounted) return;
        final granted = await DesktopPermissionHelper.requestPermission(
          context,
          type: DesktopPermissionType.microphone,
        );
        if (!granted) {
          widget.onError?.call('Microphone permission is required for voice notes');
          widget.onCancel();
          return;
        }
      } else if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final mic = await Permission.microphone.request();
        if (!mic.isGranted) {
          widget.onError?.call('Microphone permission is required for voice notes');
          widget.onCancel();
          return;
        }
      }

      if (!await _recorder.hasPermission()) {
        widget.onError?.call('Microphone permission denied');
        widget.onCancel();
        return;
      }

      final targetPath = await _resolveOutputPath();
      _outputPath = targetPath;

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: targetPath,
      );

      HapticFeedback.mediumImpact();

      _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _elapsedSeconds++);
        if (_elapsedSeconds >= _maxDurationSeconds) {
          _handleSend();
        }
      });

      _ampTimer = Timer.periodic(const Duration(milliseconds: 90), (_) async {
        if (!mounted || _isStopping) return;
        try {
          final amp = await _recorder.getAmplitude();
          // Normalize dBFS (-55 dB .. 0 dB) into 0.12 .. 1.0
          final normalized = ((amp.current + 55.0) / 55.0).clamp(0.12, 1.0);
          if (mounted) {
            setState(() {
              _amplitudes.removeAt(0);
              _amplitudes.add(normalized);
            });
          }
        } catch (_) {}
      });
    } catch (e) {
      debugPrint('[VoiceRecordBar] Failed to start recording: $e');
      widget.onError?.call('Could not start voice recording');
      widget.onCancel();
    }
  }

  Future<String> _resolveOutputPath() async {
    final fileName = 'QUEST_VN_${DateTime.now().millisecondsSinceEpoch}.m4a';
    if (kIsWeb) return fileName;
    try {
      final dirs = QuestStorageDirectories();
      await dirs.ensureInitialized();
      final weekDir = await dirs.voiceNotesWeekDir();
      return p.join(weekDir.path, fileName);
    } catch (_) {
      final tmp = await getTemporaryDirectory();
      return p.join(tmp.path, fileName);
    }
  }

  Future<void> _handleCancel() async {
    if (_isStopping) return;
    _isStopping = true;
    HapticFeedback.lightImpact();
    _elapsedTimer?.cancel();
    _ampTimer?.cancel();
    try {
      final stoppedPath = await _recorder.stop();
      final pathToDelete = stoppedPath ?? _outputPath;
      if (!kIsWeb && pathToDelete != null && pathToDelete.isNotEmpty) {
        final f = File(pathToDelete);
        if (await f.exists()) await f.delete();
      }
    } catch (_) {}
    if (mounted) widget.onCancel();
  }

  Future<void> _handleStopForPreview() async {
    if (_isStopping || _isPreviewing) return;
    _isStopping = true;
    HapticFeedback.selectionClick();
    _elapsedTimer?.cancel();
    _ampTimer?.cancel();
    try {
      final path = await _recorder.stop() ?? _outputPath;
      if (path == null || path.isEmpty) {
        widget.onError?.call('Voice recording was empty');
        if (mounted) widget.onCancel();
        return;
      }
      _outputPath = path;
      if (!kIsWeb) {
        final ctrl = VideoPlayerController.file(File(path));
        await ctrl.initialize();
        ctrl.addListener(() {
          if (!mounted) return;
          final ended = ctrl.value.duration > Duration.zero &&
              ctrl.value.position >= ctrl.value.duration &&
              !ctrl.value.isPlaying;
          if (ended) {
            ctrl.seekTo(Duration.zero);
            setState(() => _isPreviewPlaying = false);
          } else if (_isPreviewPlaying != ctrl.value.isPlaying) {
            setState(() => _isPreviewPlaying = ctrl.value.isPlaying);
          }
        });
        _previewController = ctrl;
      }
      if (mounted) {
        setState(() {
          _isPreviewing = true;
          _isStopping = false;
        });
      }
    } catch (e) {
      debugPrint('[VoiceRecordBar] Preview stop error: $e');
      if (mounted) widget.onCancel();
    }
  }

  Future<void> _togglePreviewPlayback() async {
    final ctrl = _previewController;
    if (ctrl == null) return;
    HapticFeedback.selectionClick();
    if (ctrl.value.isPlaying) {
      await ctrl.pause();
    } else {
      await ctrl.play();
    }
  }

  Future<void> _handleSend() async {
    if (_isPreviewing) {
      final path = _outputPath;
      if (path == null || path.isEmpty) {
        if (mounted) widget.onCancel();
        return;
      }
      await _previewController?.dispose();
      _previewController = null;
      final duration = _elapsedSeconds < 1 ? 1 : _elapsedSeconds;
      if (mounted) widget.onSend(duration, path);
      return;
    }
    if (_isStopping) return;
    _isStopping = true;
    HapticFeedback.mediumImpact();
    _elapsedTimer?.cancel();
    _ampTimer?.cancel();

    final duration = _elapsedSeconds < 1 ? 1 : _elapsedSeconds;
    try {
      final path = await _recorder.stop() ?? _outputPath;
      if (path == null || path.isEmpty) {
        widget.onError?.call('Voice recording was empty');
        if (mounted) widget.onCancel();
        return;
      }
      if (mounted) widget.onSend(duration, path);
    } catch (e) {
      debugPrint('[VoiceRecordBar] Failed to stop recording: $e');
      widget.onError?.call('Could not finalize voice note');
      if (mounted) widget.onCancel();
    }
  }

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _ampTimer?.cancel();
    _pulseCtrl.dispose();
    _previewController?.dispose();
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: isDark ? colors.surface : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: colors.crimson.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                // Cancel / Trash button
                IconButton(
                  tooltip: 'Cancel recording',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  icon: Icon(LucideIcons.trash2, color: colors.crimson, size: 19),
                  onPressed: _handleCancel,
                ),
                const SizedBox(width: 4),
                // Pulsing red recording dot (or Play/Pause in locked preview)
                if (_isPreviewing)
                  IconButton(
                    tooltip: _isPreviewPlaying ? 'Pause' : 'Play',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    icon: Icon(
                      _isPreviewPlaying ? LucideIcons.pause : LucideIcons.play,
                      color: widget.sendColor,
                      size: 19,
                    ),
                    onPressed: _togglePreviewPlayback,
                  )
                else
                  FadeTransition(
                    opacity: Tween<double>(begin: 0.3, end: 1.0).animate(_pulseCtrl),
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: colors.crimson,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                // Elapsed timer
                Text(
                  _formatDuration(_elapsedSeconds),
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 10),
                // Live animated waveform bars
                Expanded(
                  child: SizedBox(
                    height: 26,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: _amplitudes
                          .map(
                            (level) => AnimatedContainer(
                              duration: const Duration(milliseconds: 80),
                              width: 2.5,
                              height: (level * 24).clamp(3.0, 24.0),
                              decoration: BoxDecoration(
                                color: widget.sendColor.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (widget.isLocked && !_isPreviewing) ...[
          IconButton(
            tooltip: 'Preview',
            onPressed: _handleStopForPreview,
            icon: Icon(LucideIcons.square, color: colors.crimson, size: 18),
            style: IconButton.styleFrom(
              backgroundColor: colors.crimson.withValues(alpha: 0.14),
              minimumSize: const Size(40, 40),
            ),
          ),
          const SizedBox(width: 6),
        ],
        // Prominent circular Send button
        GestureDetector(
          onTap: _handleSend,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: widget.sendColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: widget.sendColor.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                LucideIcons.sendHorizontal,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
