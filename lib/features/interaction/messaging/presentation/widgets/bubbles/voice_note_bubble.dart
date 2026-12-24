import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/quest_media_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/domain/waveform_normalizer.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

class VoiceNoteBubble extends ConsumerStatefulWidget {
  final int durationSeconds;
  final bool isMe;
  final String? mediaUrl;
  final int? fileSizeBytes;
  final List<double>? waveform;
  final String? senderName;
  final String? senderAvatarUrl;
  final String? time;
  final MessageStatus? status;
  final String? messageId;
  final bool isPlayed;
  final VoidCallback? onVoicePlayed;

  const VoiceNoteBubble({
    super.key,
    required this.durationSeconds,
    required this.isMe,
    this.mediaUrl,
    this.fileSizeBytes,
    this.waveform,
    this.senderName,
    this.senderAvatarUrl,
    this.time,
    this.status,
    this.messageId,
    this.isPlayed = false,
    this.onVoicePlayed,
  });

  @override
  ConsumerState<VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

class _VoiceNoteBubbleState extends ConsumerState<VoiceNoteBubble> {
  static const int _autoDownloadLimitBytes = 1024 * 1024; // 1 MB

  String? _localPath;
  bool _isDownloading = false;
  bool _downloadFailed = false;
  bool _cancelled = false;
  bool _hasPlaybackError = false;

  VideoPlayerController? _player;
  bool _isInitialized = false;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  static const List<double> _speeds = [1.0, 1.5, 2.0];
  int _speedIndex = 0;
  late bool _isPlayedLocal;

  void _cycleSpeed() {
    HapticFeedback.selectionClick();
    setState(() => _speedIndex = (_speedIndex + 1) % _speeds.length);
    _player?.setPlaybackSpeed(_speeds[_speedIndex]);
  }

  List<double> get _bars => WaveformNormalizer.normalize40(widget.waveform);

  @override
  void initState() {
    super.initState();
    _duration = Duration(seconds: widget.durationSeconds);
    _isPlayedLocal = widget.isPlayed;
    _checkLocalCache();
  }

  @override
  void didUpdateWidget(covariant VoiceNoteBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlayed && !_isPlayedLocal) {
      _isPlayedLocal = true;
    }
    if (oldWidget.mediaUrl != widget.mediaUrl) {
      _disposePlayer();
      _localPath = null;
      _isDownloading = false;
      _downloadFailed = false;
      _cancelled = false;
      _duration = Duration(seconds: widget.durationSeconds);
      _position = Duration.zero;
      _checkLocalCache();
    }
  }

  @override
  void dispose() {
    _disposePlayer();
    super.dispose();
  }

  void _disposePlayer() {
    _player?.removeListener(_onPlayerTick);
    _player?.dispose();
    _player = null;
    _isInitialized = false;
    _isPlaying = false;
  }

  Map<String, String> _authHeadersFor(String url) {
    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    if (token != null && token.isNotEmpty && url.contains('supabase.co')) {
      return {'Authorization': 'Bearer $token'};
    }
    return const {};
  }

  Future<bool> _initPlayer(String path) async {
    _disposePlayer();
    final isRemote = path.startsWith('http://') || path.startsWith('https://');
    if (!isRemote && !kIsWeb) {
      final f = File(path);
      if (!f.existsSync() || f.lengthSync() == 0) {
        debugPrint('[VoiceNoteBubble] Local voice note missing or empty: $path');
        return false;
      }
    }

    final controller = (isRemote || kIsWeb)
        ? VideoPlayerController.networkUrl(
            Uri.parse(path),
            httpHeaders: _authHeadersFor(path),
          )
        : VideoPlayerController.file(File(path));

    _player = controller;
    controller.addListener(_onPlayerTick);
    try {
      await controller.initialize();
      if (!mounted) return false;
      setState(() {
        _isInitialized = true;
        _hasPlaybackError = false;
        if (controller.value.duration > Duration.zero) {
          _duration = controller.value.duration;
        }
      });
      return true;
    } catch (e) {
      debugPrint('[VoiceNoteBubble] Player init error: $e');
      _disposePlayer();
      if (mounted) setState(() => _hasPlaybackError = true);
      return false;
    }
  }

  void _onPlayerTick() {
    final c = _player;
    if (c == null || !mounted) return;
    final val = c.value;
    final ended = val.isInitialized &&
        val.duration > Duration.zero &&
        val.position >= val.duration &&
        !val.isPlaying;

    setState(() {
      _position = ended ? Duration.zero : val.position;
      if (val.duration > Duration.zero) {
        _duration = val.duration;
      }
      _isPlaying = val.isPlaying;
    });

    if (ended) {
      c.seekTo(Duration.zero);
    }
  }

  void _markPlayedIfNeeded() {
    if (!_isPlayedLocal) {
      setState(() => _isPlayedLocal = true);
      widget.onVoicePlayed?.call();
    }
  }

  Future<void> _togglePlayPause() async {
    HapticFeedback.selectionClick();
    final c = _player;
    if (c == null || !_isInitialized) {
      if (_localPath != null) {
        final ok = await _initPlayer(_localPath!);
        if (ok) {
          _markPlayedIfNeeded();
          await _player?.play();
        }
      }
      return;
    }
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      _markPlayedIfNeeded();
      await c.play();
    }
  }

  Future<void> _checkLocalCache() async {
    final url = widget.mediaUrl;
    if (url == null || url.isEmpty) return;

    final isRemote = url.startsWith('http://') || url.startsWith('https://');
    if (!isRemote || kIsWeb) {
      if (mounted) setState(() => _localPath = url);
      return;
    }

    final size = widget.fileSizeBytes;
    if (size == null || size <= _autoDownloadLimitBytes) {
      await _startDownload();
    }
  }

  Future<void> _startDownload() async {
    final url = widget.mediaUrl;
    if (url == null || url.isEmpty || _isDownloading) return;

    _cancelled = false;
    if (mounted) {
      setState(() {
        _isDownloading = true;
        _downloadFailed = false;
      });
    }

    try {
      final mediaStorage = ref.read(questMediaStorageProvider);
      final record = await mediaStorage.downloadAndStore(
        remoteUrl: url,
        category: QuestMediaCategory.voiceNotes,
        ownerType: 'voice_note',
        ownerId: 'vn_${url.hashCode.abs()}',
        preferredExtension: '.m4a',
        headers: _authHeadersFor(url),
      );
      if (_cancelled) return;
      if (record != null && mounted) {
        setState(() {
          _localPath = record.localPath;
          _downloadFailed = false;
        });
      } else if (mounted) {
        setState(() => _downloadFailed = true);
      }
    } catch (e) {
      debugPrint('[VoiceNoteBubble] Download error: $e');
      if (!_cancelled && mounted) {
        setState(() => _downloadFailed = true);
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  void _cancelDownload() {
    HapticFeedback.selectionClick();
    setState(() {
      _cancelled = true;
      _isDownloading = false;
    });
  }

  String _formatDuration(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = (total ~/ 60).toString().padLeft(1, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.isMe ? Colors.white : context.colors.textPrimary;
    final accent = widget.isMe ? Colors.white : context.colors.questBlue;
    final isSending = widget.isMe && widget.status == MessageStatus.pending;

    if (_localPath != null && _localPath!.isNotEmpty) {
      final maxMs = _duration.inMilliseconds > 0
          ? _duration.inMilliseconds.toDouble()
          : 1.0;
      final posMs = _position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
      final progress = (posMs / maxMs).clamp(0.0, 1.0);
      final bars = _bars;
      final dotColor = context.colors.skyBlue;
      final micBadgeColor = _isPlayedLocal
          ? context.colors.skyBlue
          : context.colors.textMuted;

      final avatarOrSpeed = AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(scale: anim, child: child),
        ),
        child: _isPlaying
            ? GestureDetector(
                key: const ValueKey('speed_pill'),
                onTap: _cycleSpeed,
                child: Container(
                  width: 44,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${_speeds[_speedIndex].toStringAsFixed(_speeds[_speedIndex] == 1.5 ? 1 : 0)}x',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              )
            : SizedBox(
                key: const ValueKey('avatar_badge'),
                width: 44,
                height: 44,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AppAvatar(
                      name: widget.senderName ?? 'User',
                      avatarUrl: widget.senderAvatarUrl,
                      radius: 21,
                    ),
                    Positioned(
                      right: widget.isMe ? -2 : null,
                      left: widget.isMe ? null : -2,
                      bottom: -2,
                      child: Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          color: widget.isMe
                              ? context.colors.questBlue
                              : context.colors.surface,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.mic,
                          size: 11,
                          color: micBadgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      );

      final playButton = GestureDetector(
        onTap: _togglePlayPause,
        child: SizedBox(
          width: 34,
          height: 34,
          child: Center(
            child: Icon(
              _hasPlaybackError
                  ? LucideIcons.rotateCcw
                  : (_isPlaying ? LucideIcons.pause : LucideIcons.play),
              size: 22,
              color: _hasPlaybackError
                  ? Colors.amberAccent
                  : fg.withValues(alpha: 0.9),
            ),
          ),
        ),
      );

      final waveformAndMeta = Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (ctx, constraints) {
                final w = constraints.maxWidth > 0 ? constraints.maxWidth : 140.0;
                void seekFromDx(double dx) {
                  final frac = (dx / w).clamp(0.0, 1.0);
                  final target = Duration(milliseconds: (frac * maxMs).round());
                  if (_player != null && _isInitialized) {
                    _player!.seekTo(target);
                  }
                  setState(() => _position = target);
                }

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => seekFromDx(d.localPosition.dx),
                  onHorizontalDragUpdate: (d) => seekFromDx(d.localPosition.dx),
                  child: SizedBox(
                    height: 28,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: List.generate(bars.length, (i) {
                            final barFrac = i / bars.length;
                            final isPlayed = barFrac <= progress;
                            return Container(
                              width: 2.4,
                              height: 6 + (bars[i] * 18),
                              decoration: BoxDecoration(
                                color: isPlayed
                                    ? dotColor
                                    : fg.withValues(alpha: 0.34),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            );
                          }),
                        ),
                        Positioned(
                          left: (progress * (w - 10)).clamp(0.0, w - 10),
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Text(
                  _isPlaying
                      ? _formatDuration(_position)
                      : _formatDuration(_duration),
                  style: TextStyle(
                    color: fg.withValues(alpha: 0.72),
                    fontSize: 11,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                if (widget.time != null && widget.time!.isNotEmpty)
                  BubbleMetaRow(
                    time: widget.time!,
                    status: widget.status,
                    messageId: widget.messageId,
                    isMe: widget.isMe,
                  ),
              ],
            ),
          ],
        ),
      );

      return SizedBox(
        width: 256,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: widget.isMe
              ? [
                  avatarOrSpeed,
                  const SizedBox(width: 6),
                  playButton,
                  const SizedBox(width: 4),
                  waveformAndMeta,
                ]
              : [
                  playButton,
                  const SizedBox(width: 4),
                  waveformAndMeta,
                  const SizedBox(width: 8),
                  avatarOrSpeed,
                ],
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            if (_isDownloading) {
              _cancelDownload();
            } else {
              _startDownload();
            }
          },
          child: SizedBox(
            width: 38,
            height: 38,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: widget.isMe ? 0.22 : 0.14),
                  ),
                ),
                if (_isDownloading || isSending) ...[
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: accent,
                    ),
                  ),
                  if (_isDownloading && !isSending)
                    Icon(LucideIcons.x, size: 16, color: accent),
                ] else if (_downloadFailed) ...[
                  Icon(LucideIcons.rotateCcw, size: 16, color: Colors.amberAccent),
                ] else ...[
                  Icon(LucideIcons.play, size: 16, color: accent),
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: widget.isMe
                            ? context.colors.questBlue
                            : context.colors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: accent, width: 1),
                      ),
                      child: Icon(
                        LucideIcons.arrowDown,
                        size: 8.5,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          isSending
              ? 'Sending...'
              : (_isDownloading
                  ? 'Downloading...'
                  : (_downloadFailed ? 'Retry' : _formatDuration(_duration))),
          style: TextStyle(
            color: fg,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
