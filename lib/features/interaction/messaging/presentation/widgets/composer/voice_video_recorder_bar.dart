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

enum NoteCaptureMode { audio, roundVideo }

enum RecordingPhase { idle, holding, locked, pausedReview }

/// Unified WhatsApp × Telegram dual-mode Voice & Round Video gesture recorder:
/// - Single tap (when idle): toggles between Mic (`audio`) and Round Video (`roundVideo`).
/// - Long press hold: starts recording with audio-reactive pulsing halo,
///   `< Slide to cancel` (`dx <= -85`), and `^ Lock` (`dy <= -70`).
/// - Locked mode: hands-free 2-row deck with live scrolling waveform bars,
///   Pause/Resume, Delete, and Send (emitting a normalized 48-bar waveform).
class VoiceVideoRecorderBar extends StatefulWidget {
  final Color accentColor;
  final void Function(NoteCaptureMode mode)? onRecordingStarted;
  final void Function(RecordingPhase phase, NoteCaptureMode mode)?
      onPhaseChanged;
  final VoidCallback? onCancelRecording;
  final void Function(
    int durationSeconds,
    String? filePath,
    List<double> waveform,
  )? onSendAudio;
  final VoidCallback? onRequestRoundVideoCapture;
  final ValueChanged<String>? onError;

  /// Optional external amplitude stream (`0.0..1.0`) for testing or custom meters.
  final Stream<double>? amplitudeStream;

  /// Set `false` in widget tests to test the gesture state machine without
  /// invoking platform microphone plugins.
  final bool enablePlatformRecorder;

  const VoiceVideoRecorderBar({
    super.key,
    required this.accentColor,
    this.onRecordingStarted,
    this.onPhaseChanged,
    this.onCancelRecording,
    this.onSendAudio,
    this.onRequestRoundVideoCapture,
    this.onError,
    this.amplitudeStream,
    this.enablePlatformRecorder = true,
  });

  @override
  State<VoiceVideoRecorderBar> createState() => _VoiceVideoRecorderBarState();
}

class _VoiceVideoRecorderBarState extends State<VoiceVideoRecorderBar> {
  static const double _cancelThresholdX = -85.0;
  static const double _lockThresholdY = -70.0;
  static const int _maxBars = 48;
  static const int _maxDurationSeconds = 300;

  NoteCaptureMode _mode = NoteCaptureMode.audio;
  RecordingPhase _phase = RecordingPhase.idle;
  Offset _dragDelta = Offset.zero;
  Duration _elapsed = Duration.zero;
  double _liveAmp = 0.25;
  final List<double> _waveformBars = [];

  AudioRecorder? _recorder;
  String? _outputPath;
  Timer? _clockTimer;
  Timer? _ampTimer;
  StreamSubscription<double>? _ampSub;
  bool _isFinalizing = false;

  void _setPhase(RecordingPhase next) {
    if (_phase == next) return;
    setState(() => _phase = next);
    widget.onPhaseChanged?.call(next, _mode);
  }

  void _toggleMode() {
    HapticFeedback.selectionClick();
    setState(() {
      _mode = _mode == NoteCaptureMode.audio
          ? NoteCaptureMode.roundVideo
          : NoteCaptureMode.audio;
    });
  }

  Future<void> _beginHold() async {
    if (_phase != RecordingPhase.idle) return;
    HapticFeedback.mediumImpact();

    if (_mode == NoteCaptureMode.roundVideo &&
        widget.onRequestRoundVideoCapture != null) {
      widget.onRequestRoundVideoCapture!();
      return;
    }

    _waveformBars.clear();
    _elapsed = Duration.zero;
    _dragDelta = Offset.zero;
    _isFinalizing = false;
    _setPhase(RecordingPhase.holding);
    widget.onRecordingStarted?.call(_mode);

    if (widget.enablePlatformRecorder && _mode == NoteCaptureMode.audio) {
      final ok = await _startNativeAudioRecorder();
      // Guard against quick press-and-release while native recorder was starting
      if (!mounted || _phase == RecordingPhase.idle || _isFinalizing) {
        if (ok && _recorder != null) {
          try {
            final leaked = await _recorder!.stop();
            if (!kIsWeb && leaked != null && leaked.isNotEmpty) {
              final f = File(leaked);
              if (await f.exists()) await f.delete();
            }
          } catch (_) {}
        }
        return;
      }
      if (!ok) {
        _setPhase(RecordingPhase.idle);
        widget.onCancelRecording?.call();
        return;
      }
    }

    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      if (_phase == RecordingPhase.holding || _phase == RecordingPhase.locked) {
        setState(() {
          _elapsed += const Duration(milliseconds: 100);
        });
        if (_elapsed.inSeconds >= _maxDurationSeconds) {
          _finish(cancelled: false);
        }
      }
    });

    _ampSub?.cancel();
    if (widget.amplitudeStream != null) {
      _ampSub = widget.amplitudeStream!.listen(_pushAmplitude);
    } else if (widget.enablePlatformRecorder && _recorder != null) {
      _ampTimer?.cancel();
      _ampTimer = Timer.periodic(const Duration(milliseconds: 85), (_) async {
        if (!mounted || _isFinalizing) return;
        if (_phase != RecordingPhase.holding &&
            _phase != RecordingPhase.locked) {
          return;
        }
        try {
          final amp = await _recorder!.getAmplitude();
          final norm = ((amp.current + 55.0) / 55.0).clamp(0.12, 1.0);
          _pushAmplitude(norm);
        } catch (_) {}
      });
    }
  }

  void _pushAmplitude(double norm) {
    if (!mounted) return;
    if (_phase != RecordingPhase.holding && _phase != RecordingPhase.locked) {
      return;
    }
    setState(() {
      _liveAmp = norm.clamp(0.1, 1.0);
      _waveformBars.add(_liveAmp);
      if (_waveformBars.length > _maxBars) {
        _waveformBars.removeAt(0);
      }
    });
  }

  Future<bool> _startNativeAudioRecorder() async {
    try {
      if (DesktopPermissionHelper.isDesktop) {
        if (!mounted) return false;
        final granted = await DesktopPermissionHelper.requestPermission(
          context,
          type: DesktopPermissionType.microphone,
        );
        if (!granted) {
          widget.onError?.call('Microphone permission is required');
          return false;
        }
      } else if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final status = await Permission.microphone.request();
        if (!status.isGranted) {
          widget.onError?.call('Microphone permission is required');
          return false;
        }
      }

      _recorder ??= AudioRecorder();
      if (!await _recorder!.hasPermission()) {
        widget.onError?.call('Microphone permission denied');
        return false;
      }

      final path = await _resolveOutputPath();
      _outputPath = path;
      await _recorder!.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );
      return true;
    } catch (e) {
      debugPrint('[VoiceVideoRecorderBar] start error: $e');
      widget.onError?.call('Could not start voice recording');
      return false;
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

  void _updateDrag(Offset delta) {
    if (_phase != RecordingPhase.holding) return;
    setState(() => _dragDelta = delta);

    if (_dragDelta.dx <= _cancelThresholdX) {
      HapticFeedback.heavyImpact();
      _finish(cancelled: true);
      return;
    }

    if (_dragDelta.dy <= _lockThresholdY) {
      HapticFeedback.mediumImpact();
      _dragDelta = Offset.zero;
      _setPhase(RecordingPhase.locked);
    }
  }

  void _endHold() {
    if (_phase == RecordingPhase.holding) {
      final tooShort =
          _elapsed.inMilliseconds < 200 && widget.enablePlatformRecorder;
      HapticFeedback.lightImpact();
      _finish(cancelled: tooShort);
    }
  }

  Future<void> _togglePauseResume() async {
    HapticFeedback.lightImpact();
    if (_phase == RecordingPhase.locked) {
      try {
        await _recorder?.pause();
      } catch (_) {}
      _setPhase(RecordingPhase.pausedReview);
    } else if (_phase == RecordingPhase.pausedReview) {
      try {
        await _recorder?.resume();
      } catch (_) {}
      _setPhase(RecordingPhase.locked);
    }
  }

  Future<void> _finish({required bool cancelled}) async {
    if (_isFinalizing) return;
    _isFinalizing = true;
    _clockTimer?.cancel();
    _ampTimer?.cancel();
    _ampSub?.cancel();

    final durationSec = _elapsed.inSeconds < 1 ? 1 : _elapsed.inSeconds;
    final waveformSnapshot = _waveformBars.isEmpty
        ? List<double>.filled(24, 0.25)
        : List<double>.of(_waveformBars);

    String? finalPath = _outputPath;
    if (widget.enablePlatformRecorder && _recorder != null) {
      try {
        final stopped = await _recorder!.stop();
        if (stopped != null && stopped.isNotEmpty) {
          finalPath = stopped;
        }
      } catch (_) {}

      if (cancelled && !kIsWeb && finalPath != null && finalPath.isNotEmpty) {
        try {
          final f = File(finalPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }

    _outputPath = null;
    if (mounted) {
      _dragDelta = Offset.zero;
      _setPhase(RecordingPhase.idle);
    }

    if (cancelled) {
      widget.onCancelRecording?.call();
      return;
    }

    if (widget.enablePlatformRecorder && !kIsWeb) {
      final hasValidFile = finalPath != null &&
          finalPath.isNotEmpty &&
          await File(finalPath).exists() &&
          await File(finalPath).length() > 0;
      if (!hasValidFile) {
        debugPrint(
          '[VoiceVideoRecorderBar] Recorded audio file missing or empty: $finalPath',
        );
        widget.onError?.call('Voice recording failed (empty audio file).');
        widget.onCancelRecording?.call();
        return;
      }
    }

    widget.onSendAudio?.call(durationSec, finalPath, waveformSnapshot);
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _ampTimer?.cancel();
    _ampSub?.cancel();
    _recorder?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == RecordingPhase.locked ||
        _phase == RecordingPhase.pausedReview) {
      return _buildLockedDeck(context);
    }

    final isHolding = _phase == RecordingPhase.holding;
    final colors = context.colors;

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.centerRight,
      children: [
        // Floating Lock Indicator pill above finger while holding
        if (isHolding)
          Positioned(
            right: 4,
            bottom: 62 + (_dragDelta.dy.clamp(-60.0, 0.0) * -0.45),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: colors.border),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 10,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.lock, color: colors.textPrimary, size: 17),
                  const SizedBox(height: 4),
                  Icon(
                    LucideIcons.chevronUp,
                    color: colors.textMuted,
                    size: 15,
                  ),
                ],
              ),
            ),
          ),

        // Holding Bar: red pulsing dot + timer + < Slide to cancel
        if (isHolding)
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: colors.crimson.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.fiber_manual_record,
                  color: Colors.redAccent,
                  size: 14,
                ),
                const SizedBox(width: 8),
                Text(
                  _formatDuration(_elapsed),
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Transform.translate(
                      offset: Offset(
                        _dragDelta.dx.clamp(_cancelThresholdX, 0.0),
                        0,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.chevronLeft,
                              color: colors.textMuted,
                              size: 18,
                            ),
                            Text(
                              'Slide to cancel',
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 58),
              ],
            ),
          ),

        // Audio-reactive halo + Gesture Trigger FAB
        GestureDetector(
          onTap: _phase == RecordingPhase.idle ? _toggleMode : null,
          onLongPressStart: (_) => _beginHold(),
          onLongPressMoveUpdate: (d) => _updateDrag(d.offsetFromOrigin),
          onLongPressEnd: (_) => _endHold(),
          onLongPressCancel: () {
            if (_phase == RecordingPhase.holding) _finish(cancelled: true);
          },
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (isHolding)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 90),
                  width: 56 + (_liveAmp * 34),
                  height: 56 + (_liveAmp * 34),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.accentColor.withValues(alpha: 0.22),
                  ),
                ),
              AnimatedScale(
                scale: isHolding ? 1.32 : 1.0,
                duration: const Duration(milliseconds: 130),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: widget.accentColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: widget.accentColor.withValues(alpha: 0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: anim, child: child),
                    child: Icon(
                      _mode == NoteCaptureMode.audio
                          ? LucideIcons.mic
                          : LucideIcons.video,
                      key: ValueKey(_mode),
                      color: Colors.white,
                      size: 21,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLockedDeck(BuildContext context) {
    final colors = context.colors;
    final isPaused = _phase == RecordingPhase.pausedReview;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.fiber_manual_record,
                color: isPaused ? colors.textMuted : Colors.redAccent,
                size: 12,
              ),
              const SizedBox(width: 6),
              Text(
                _formatDuration(_elapsed),
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 26,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: _waveformBars.map((amp) {
                      return Container(
                        width: 3,
                        height: 5 + (amp * 20),
                        margin: const EdgeInsets.symmetric(horizontal: 1.2),
                        decoration: BoxDecoration(
                          color: isPaused
                              ? colors.textMuted
                              : widget.accentColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Discard voice note',
                icon: Icon(LucideIcons.trash2, color: colors.crimson),
                onPressed: () => _finish(cancelled: true),
              ),
              IconButton(
                tooltip: isPaused ? 'Resume recording' : 'Pause recording',
                icon: Icon(
                  isPaused ? LucideIcons.mic : LucideIcons.pause,
                  color: Colors.redAccent,
                  size: 26,
                ),
                onPressed: _togglePauseResume,
              ),
              GestureDetector(
                onTap: () => _finish(cancelled: false),
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: widget.accentColor,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.send,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
