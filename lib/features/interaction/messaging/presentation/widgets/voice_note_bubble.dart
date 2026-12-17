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

  const VoiceNoteBubble({
    super.key,
    required this.durationSeconds,
    required this.isMe,
    this.mediaUrl,
  });

  @override
  ConsumerState<VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

class _VoiceNoteBubbleState extends ConsumerState<VoiceNoteBubble> {
  String? _localPath;
  bool _isDownloading = false;
  bool _downloadFailed = false;

  @override
  void initState() {
    super.initState();
    _prepareAudio();
  }

  @override
  void didUpdateWidget(covariant VoiceNoteBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mediaUrl != widget.mediaUrl) {
      _localPath = null;
      _downloadFailed = false;
      _prepareAudio();
    }
  }

  Future<void> _prepareAudio() async {
    final url = widget.mediaUrl;
    if (url == null || url.isEmpty) return;

    final isRemote = url.startsWith('http://') || url.startsWith('https://');
    if (!isRemote) {
      if (mounted) setState(() => _localPath = url);
      return;
    }

    if (kIsWeb) {
      if (mounted) setState(() => _localPath = url);
      return;
    }

    if (_isDownloading) return;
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
      );
      if (record != null) {
        if (mounted) setState(() => _localPath = record.localPath);
      } else {
        if (mounted) setState(() => _downloadFailed = true);
      }
    } catch (e) {
      debugPrint('[VoiceNoteBubble] Prepare error: $e');
      if (mounted) setState(() => _downloadFailed = true);
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(1, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_isDownloading)
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              _prepareAudio();
            },
            child: Icon(
              _downloadFailed || widget.mediaUrl != null
                  ? LucideIcons.download
                  : LucideIcons.play,
              size: 18,
              color: fg,
            ),
          ),
        const SizedBox(width: 8),
        Text(
          _isDownloading ? 'Downloading...' : _formatDuration(widget.durationSeconds),
          style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
