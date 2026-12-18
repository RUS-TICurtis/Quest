import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/quest_media_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:voice_note_kit/voice_note_kit.dart';

class VoiceNoteBubble extends ConsumerStatefulWidget {
  final int durationSeconds;
  final bool isMe;
  final String? mediaUrl;
  final int? fileSizeBytes;

  const VoiceNoteBubble({
    super.key,
    required this.durationSeconds,
    required this.isMe,
    this.mediaUrl,
    this.fileSizeBytes,
  });

  @override
  ConsumerState<VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

class _VoiceNoteBubbleState extends ConsumerState<VoiceNoteBubble> {
  String? _localPath;
  bool _isDownloading = false;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    _checkLocalCache();
  }

  @override
  void didUpdateWidget(covariant VoiceNoteBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mediaUrl != widget.mediaUrl) {
      _localPath = null;
      _isDownloading = false;
      _cancelled = false;
      _checkLocalCache();
    }
  }

  static const int _autoDownloadLimitBytes = 1024 * 1024; // 1 MB

  Future<void> _checkLocalCache() async {
    final url = widget.mediaUrl;
    if (url == null || url.isEmpty) return;

    final isRemote = url.startsWith('http://') || url.startsWith('https://');
    if (!isRemote || kIsWeb || widget.isMe) {
      // Sender's own voice note or local file: ready to play immediately.
      if (mounted) setState(() => _localPath = url);
      return;
    }

    // Receiver: auto-download in background if <= 1 MB (or size unknown).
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
      setState(() => _isDownloading = true);
    }

    try {
      final mediaStorage = ref.read(questMediaStorageProvider);
      final record = await mediaStorage.downloadAndStore(
        remoteUrl: url,
        category: QuestMediaCategory.voiceNotes,
        ownerType: 'voice_note',
        ownerId: 'vn_${url.hashCode.abs()}',
        preferredExtension: '.m4a',
      );
      if (_cancelled) return;
      if (record != null && mounted) {
        setState(() => _localPath = record.localPath);
      }
    } catch (e) {
      debugPrint('[VoiceNoteBubble] Download error: $e');
    } finally {
      if (mounted) {
        setState(() => _isDownloading = false);
      }
    }
  }

  void _cancelDownload() {
    HapticFeedback.selectionClick();
    setState(() {
      _cancelled = true;
      _isDownloading = false;
    });
  }

  String _formatDuration(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final m = (safe ~/ 60).toString().padLeft(1, '0');
    final s = (safe % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final path = _localPath;
    if (path != null && path.isNotEmpty) {
      final isRemote = path.startsWith('http://') || path.startsWith('https://');
      return AudioPlayerWidget(
        autoPlay: false,
        autoLoad: true,
        audioPath: path,
        audioType: isRemote ? AudioType.url : AudioType.directFile,
        playerStyle: PlayerStyle.style5,
        size: 38,
        progressBarHeight: 4,
        backgroundColor: Colors.transparent,
        progressBarColor: widget.isMe ? Colors.white : context.colors.questBlue,
        progressBarBackgroundColor: widget.isMe
            ? Colors.white.withValues(alpha: 0.3)
            : context.colors.textMuted.withValues(alpha: 0.25),
        iconColor: widget.isMe ? Colors.white : context.colors.questBlue,
        shapeType: PlayIconShapeType.circular,
        showProgressBar: true,
        showTimer: true,
        width: 220,
      );
    }

    final fg = widget.isMe ? Colors.white : context.colors.textPrimary;
    final accent = widget.isMe ? Colors.white : context.colors.questBlue;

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
                if (_isDownloading) ...[
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: accent,
                    ),
                  ),
                  Icon(LucideIcons.x, size: 16, color: accent),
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
          _isDownloading
              ? 'Downloading...'
              : _formatDuration(widget.durationSeconds),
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
