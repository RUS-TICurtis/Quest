import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:quest/core/media/media_compressor.dart';
import 'package:quest/core/media/media_purpose.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/create/data/media_burn_in_exporter.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/create/domain/video_compression_estimator.dart';
import 'package:video_player/video_player.dart';

import 'widgets/edit/draggable_media_overlay.dart';
import 'widgets/edit/edit_bottom_bar.dart';
import 'widgets/edit/edit_caption_overlay.dart';
import 'widgets/edit/edit_drawing_layer.dart';
import 'widgets/edit/edit_drawing_top_bar.dart';
import 'widgets/edit/edit_filter_strip.dart';
import 'widgets/edit/edit_sticker_drawer.dart';
import 'widgets/edit/edit_top_bar.dart';
import 'widgets/edit/video_trim_playback_bar.dart';

part 'parts/media_edit_export_part.dart';

class MediaEditPreviewScreen extends ConsumerStatefulWidget {
  final CreateSubmissionPayload payload;

  const MediaEditPreviewScreen({
    super.key,
    required this.payload,
  });

  @override
  ConsumerState<MediaEditPreviewScreen> createState() =>
      _MediaEditPreviewScreenState();
}

class _MediaEditPreviewScreenState
    extends ConsumerState<MediaEditPreviewScreen> {
  final GlobalKey _canvasRepaintKey = GlobalKey();

  VideoPlayerController? _videoController;
  bool _isVideoInitialized = false;
  bool _isMuted = false;
  bool _isExporting = false;
  bool _showTrimHandles = false;
  Duration _trimStart = Duration.zero;
  Duration _trimEnd = Duration.zero;

  String? _currentMediaPath;
  bool _hasCropped = false;
  String? _lastBurnedTempPath;
  bool _isHd = false;
  int? _sourceFileSizeBytes;
  int? _preCompressedSizeBytes;
  String? _preCompressedPath;
  bool _preCompressedForHd = false;
  bool _isPreCompressing = false;
  Timer? _preCompressTimer;
  int _compressionToken = 0;

  bool _isEditingCaption = false;
  String? _editingOverlayId;
  String _draftCaption = '';
  Color _draftColor = Colors.black87;
  CaptionStyleMode _draftStyle = CaptionStyleMode.solidPill;
  CaptionFontStyle _draftFont = CaptionFontStyle.sans;
  TextAlign _draftAlign = TextAlign.center;

  bool _isDrawingMode = false;
  bool _showFilters = false;
  int _selectedFilterIndex = 0;
  Color _drawColor = Colors.white;
  static const double _drawStrokeWidth = 6.0;
  final List<MediaDrawingStroke> _strokes = [];
  MediaDrawingStroke? _activeStroke;
  final List<MediaOverlayItem> _overlayItems = [];

  bool get _hasVisualEdits =>
      _overlayItems.isNotEmpty ||
      _strokes.isNotEmpty ||
      _selectedFilterIndex != 0 ||
      _hasCropped;

  bool get _hasTrimEdits {
    final total = _videoController?.value.duration ?? Duration.zero;
    if (total <= Duration.zero) return false;
    return _trimStart > Duration.zero || _trimEnd < total;
  }

  @override
  void initState() {
    super.initState();
    _currentMediaPath = widget.payload.mediaPath;
    _isMuted = widget.payload.isMuted;
    _isHd = widget.payload.isHd;
    _lastBurnedTempPath = widget.payload.burnedMediaPath;

    if (widget.payload.overlayItems.isNotEmpty) {
      _overlayItems.addAll(widget.payload.overlayItems);
    } else {
      final initialCaption = widget.payload.overlayCaption ?? '';
      if (initialCaption.isNotEmpty) {
        _overlayItems.add(
          MediaOverlayItem(
            id: 'cap_init',
            type: MediaOverlayType.caption,
            text: initialCaption,
            y: 0.72,
            color: widget.payload.overlayColor ?? Colors.black87,
          ),
        );
      }
      for (var i = 0; i < widget.payload.stickers.length; i++) {
        _overlayItems.add(
          MediaOverlayItem(
            id: 'stk_init_$i',
            type: MediaOverlayType.sticker,
            text: widget.payload.stickers[i],
            x: (0.3 + (i % 3) * 0.2).clamp(0.15, 0.85),
            y: (0.28 + (i ~/ 3) * 0.14).clamp(0.15, 0.8),
          ),
        );
      }
    }

    if (widget.payload.isVideo && _currentMediaPath != null && !kIsWeb) {
      _initVideo(_currentMediaPath!);
    }
  }

  Future<void> _initVideo(String path) async {
    try {
      final file = File(path);
      final sizeBytes = await file.length();
      final controller = VideoPlayerController.file(file);
      _videoController = controller;
      await controller.initialize();
      final total = controller.value.duration;
      _sourceFileSizeBytes = sizeBytes;
      _trimStart = widget.payload.trimStartMs != null
          ? Duration(
              milliseconds:
                  widget.payload.trimStartMs!.clamp(0, total.inMilliseconds),
            )
          : Duration.zero;
      _trimEnd = widget.payload.trimEndMs != null
          ? Duration(
              milliseconds:
                  widget.payload.trimEndMs!.clamp(0, total.inMilliseconds),
            )
          : total;
      if (_trimEnd <= _trimStart) _trimEnd = total;

      controller.setLooping(true);
      controller.setVolume(_isMuted ? 0.0 : 1.0);
      controller.addListener(_enforceTrimBounds);
      if (_trimStart > Duration.zero) {
        await controller.seekTo(_trimStart);
      }
      await controller.play();
      if (mounted) {
        setState(() => _isVideoInitialized = true);
        _scheduleBackgroundCompression();
      }
    } catch (e) {
      debugPrint('[MediaEditPreviewScreen] Video init error: $e');
    }
  }

  void _scheduleBackgroundCompression() {
    if (!widget.payload.isVideo || kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (_hasTrimEdits) return; // Trim edits change clip bounds on upload

    _preCompressTimer?.cancel();
    final token = ++_compressionToken;
    final targetHd = _isHd;
    final sourcePath = _currentMediaPath;
    if (sourcePath == null || sourcePath.isEmpty) return;

    // Cancel any stale native encoder pass immediately.
    if (_isPreCompressing) {
      unawaited(MediaCompressor.cancelVideoCompression());
    }

    // Pass-through: skip re-encoding if source is already at/below target bitrate.
    final activeDuration = _trimEnd > _trimStart
        ? _trimEnd - _trimStart
        : (_videoController?.value.duration ?? Duration.zero);
    final predicted = VideoCompressionEstimator.estimateBytes(
      duration: activeDuration,
      isHd: targetHd,
    );
    if (_sourceFileSizeBytes != null &&
        _sourceFileSizeBytes! > 0 &&
        _sourceFileSizeBytes! <= predicted) {
      setState(() {
        _isPreCompressing = false;
        _preCompressedPath = sourcePath;
        _preCompressedSizeBytes = _sourceFileSizeBytes;
        _preCompressedForHd = targetHd;
      });
      return;
    }

    _preCompressTimer = Timer(const Duration(milliseconds: 500), () async {
      if (!mounted || token != _compressionToken) return;
      final pausePreviewForCodec = !kIsWeb && Platform.isAndroid;
      final wasPlaying =
          pausePreviewForCodec && (_videoController?.value.isPlaying ?? false);
      if (wasPlaying) {
        await _videoController?.pause();
      }
      if (!mounted || token != _compressionToken) return;
      setState(() => _isPreCompressing = true);
      File? compressed;
      try {
        compressed = await MediaCompressor.compressVideo(
          File(sourcePath),
          MediaPurpose.feed,
          isHd: targetHd,
        );
      } finally {
        if (wasPlaying && mounted && _videoController != null) {
          unawaited(_videoController!.play());
        }
      }
      if (!mounted || token != _compressionToken) return;
      int? compressedBytes;
      if (compressed != null && await compressed.exists()) {
        compressedBytes = await compressed.length();
      }
      if (!mounted || token != _compressionToken) return;
      setState(() {
        _isPreCompressing = false;
        if (compressed != null && compressedBytes != null) {
          _preCompressedPath = compressed.path;
          _preCompressedSizeBytes = compressedBytes;
          _preCompressedForHd = targetHd;
        }
      });
    });
  }

  String? get _videoMetaBadge {
    if (!widget.payload.isVideo || !_isVideoInitialized) return null;
    final activeDuration = _trimEnd > _trimStart
        ? _trimEnd - _trimStart
        : (_videoController?.value.duration ?? Duration.zero);
    final useActualBytes = !_hasTrimEdits &&
        _preCompressedForHd == _isHd &&
        _preCompressedSizeBytes != null;
    return VideoCompressionEstimator.buildBadgeLabel(
      duration: activeDuration,
      isHd: _isHd,
      sourceBytes: _sourceFileSizeBytes,
      actualCompressedBytes: useActualBytes ? _preCompressedSizeBytes : null,
    );
  }

  void _toggleHd() {
    setState(() {
      _isHd = !_isHd;
      if (_preCompressedForHd != _isHd) {
        _preCompressedSizeBytes = null;
        _preCompressedPath = null;
      }
    });
    _scheduleBackgroundCompression();
  }

  void _enforceTrimBounds() {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) return;
    if (_trimEnd <= _trimStart) return;
    final pos = controller.value.position;
    if (pos >= _trimEnd || pos < _trimStart) {
      controller.seekTo(_trimStart);
    }
  }

  @override
  void dispose() {
    _preCompressTimer?.cancel();
    _compressionToken++;
    if (_isPreCompressing) {
      unawaited(MediaCompressor.cancelVideoCompression());
    }
    _videoController?.removeListener(_enforceTrimBounds);
    _videoController?.dispose();
    super.dispose();
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
      _videoController?.setVolume(_isMuted ? 0.0 : 1.0);
    });
  }

  void _onStickerSelected(String sticker) {
    setState(() {
      _overlayItems.add(
        MediaOverlayItem(
          id: 'stk_${DateTime.now().millisecondsSinceEpoch}',
          type: MediaOverlayType.sticker,
          text: sticker,
          x: 0.5,
          y: 0.45,
        ),
      );
    });
  }

  void _openCaptionEditor({MediaOverlayItem? existing}) {
    setState(() {
      _isDrawingMode = false;
      _showFilters = false;
      _isEditingCaption = true;
      _editingOverlayId = existing?.id;
      _draftCaption = existing?.text ?? '';
      _draftColor = existing?.color ?? Colors.black87;
      _draftStyle = existing?.styleMode ?? CaptionStyleMode.solidPill;
      _draftFont = existing?.fontStyle ?? CaptionFontStyle.sans;
      _draftAlign = existing?.textAlign ?? TextAlign.center;
    });
  }

  void _commitCaptionEditor() {
    final trimmed = _draftCaption.trim();
    setState(() {
      if (_editingOverlayId != null) {
        if (trimmed.isEmpty) {
          _overlayItems.removeWhere((e) => e.id == _editingOverlayId);
        } else {
          final idx = _overlayItems.indexWhere((e) => e.id == _editingOverlayId);
          if (idx != -1) {
            _overlayItems[idx] = _overlayItems[idx].copyWith(
              text: trimmed,
              color: _draftColor,
              styleMode: _draftStyle,
              fontStyle: _draftFont,
              textAlign: _draftAlign,
            );
          }
        }
      } else if (trimmed.isNotEmpty) {
        _overlayItems.add(
          MediaOverlayItem(
            id: 'cap_${DateTime.now().millisecondsSinceEpoch}',
            type: MediaOverlayType.caption,
            text: trimmed,
            x: 0.5,
            y: 0.5,
            color: _draftColor,
            styleMode: _draftStyle,
            fontStyle: _draftFont,
            textAlign: _draftAlign,
          ),
        );
      }
      _isEditingCaption = false;
      _editingOverlayId = null;
    });
  }

  Future<void> _onCropImage() async {
    final path = _currentMediaPath;
    if (path == null || !widget.payload.isImage) return;
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cropping is available on mobile devices.')),
      );
      return;
    }

    final accent = context.colors.questBlue;
    try {
      final cropped = await ImageCropper().cropImage(
        sourcePath: path,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop Photo',
            toolbarColor: Colors.black,
            toolbarWidgetColor: Colors.white,
            activeControlsWidgetColor: accent,
            backgroundColor: Colors.black,
            lockAspectRatio: false,
          ),
          IOSUiSettings(title: 'Crop Photo'),
        ],
      );
      if (cropped != null && mounted) {
        setState(() {
          _currentMediaPath = cropped.path;
          _hasCropped = true;
        });
      }
    } catch (e) {
      debugPrint('[MediaEditPreviewScreen] Crop error: $e');
    }
  }

  void _setExporting(bool value) => setState(() => _isExporting = value);

  @override
  Widget build(BuildContext context) {
    final activeFilter = MediaColorFilterPreset.presets[_selectedFilterIndex];

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Media preview canvas (with filter, drawing, and overlays)
          RepaintBoundary(
            key: _canvasRepaintKey,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onTap: () {
                    if (_isEditingCaption) {
                      _commitCaptionEditor();
                    } else if (_videoController != null && _isVideoInitialized) {
                      if (_videoController!.value.isPlaying) {
                        _videoController!.pause();
                      } else {
                        _videoController!.play();
                      }
                    }
                  },
                  child: Center(
                    child: activeFilter.apply(_buildMediaContent()),
                  ),
                ),

                // Drawing layer
                if (_strokes.isNotEmpty || _activeStroke != null || _isDrawingMode)
                  Positioned.fill(
                    child: EditDrawingLayer(
                      strokes: _strokes,
                      activeStroke: _activeStroke,
                      isDrawingMode: _isDrawingMode,
                      onPanStart: (pt) => setState(() {
                        _activeStroke = MediaDrawingStroke(
                          points: [pt],
                          color: _drawColor,
                          strokeWidth: _drawStrokeWidth,
                        );
                      }),
                      onPanUpdate: (pt) => setState(() {
                        if (_activeStroke != null) {
                          _activeStroke = MediaDrawingStroke(
                            points: [..._activeStroke!.points, pt],
                            color: _activeStroke!.color,
                            strokeWidth: _activeStroke!.strokeWidth,
                          );
                        }
                      }),
                      onPanEnd: () => setState(() {
                        if (_activeStroke != null) {
                          _strokes.add(_activeStroke!);
                          _activeStroke = null;
                        }
                      }),
                    ),
                  ),

                // Draggable overlays
                if (_overlayItems.isNotEmpty && !_isEditingCaption)
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final canvasSize = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        return Stack(
                          clipBehavior: Clip.none,
                          children: _overlayItems.map((item) {
                            return DraggableMediaOverlay(
                              key: ValueKey(item.id),
                              item: item,
                              canvasSize: canvasSize,
                              onChanged: (updated) {
                                final idx = _overlayItems
                                    .indexWhere((e) => e.id == updated.id);
                                if (idx != -1) _overlayItems[idx] = updated;
                              },
                              onDelete: () {
                                setState(() {
                                  _overlayItems
                                      .removeWhere((e) => e.id == item.id);
                                });
                              },
                              onTap: item.type == MediaOverlayType.caption
                                  ? () => _openCaptionEditor(existing: item)
                                  : null,
                              onDoubleTap: item.type == MediaOverlayType.caption
                                  ? () => _openCaptionEditor(existing: item)
                                  : null,
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

          // 2. Top chrome (normal or drawing toolbar)
          if (!_isEditingCaption)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _isDrawingMode
                  ? EditDrawingTopBar(
                      selectedColor: _drawColor,
                      canUndo: _strokes.isNotEmpty,
                      onSelectColor: (c) => setState(() => _drawColor = c),
                      onUndo: () => setState(() => _strokes.removeLast()),
                      onDone: () => setState(() => _isDrawingMode = false),
                    )
                  : EditTopBar(
                      isVideo: widget.payload.isVideo,
                      isMuted: _isMuted,
                      isCaptionActive: _overlayItems
                          .any((e) => e.type == MediaOverlayType.caption),
                      isDrawingActive: _strokes.isNotEmpty,
                      isFilterActive:
                          _showFilters || _selectedFilterIndex != 0,
                      isTrimActive: _showTrimHandles || _hasTrimEdits,
                      isHd: _isHd,
                      isCompressing: _isPreCompressing,
                      videoMetaBadge: _videoMetaBadge,
                      onDiscard: _onDiscard,
                      onToggleMute: _toggleMute,
                      onToggleHd: (!kIsWeb &&
                              (Platform.isAndroid || Platform.isIOS))
                          ? _toggleHd
                          : null,
                      onToggleCaption: () => _openCaptionEditor(),
                      onToggleDrawing: () => setState(() {
                        _isDrawingMode = true;
                        _showFilters = false;
                      }),
                      onToggleFilters: () =>
                          setState(() => _showFilters = !_showFilters),
                      onToggleCropping: (!kIsWeb &&
                              (Platform.isAndroid || Platform.isIOS))
                          ? _onCropImage
                          : null,
                      onToggleTrim: () =>
                          setState(() => _showTrimHandles = !_showTrimHandles),
                      onOpenStickers: () => EditStickerDrawer.show(
                        context,
                        onSelected: _onStickerSelected,
                      ),
                    ),
            ),

          // 3. Bottom stack: optional filter strip, video playback/trim bar, Next button
          if (!_isEditingCaption && !_isDrawingMode)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_showFilters) ...[
                    EditFilterStrip(
                      selectedIndex: _selectedFilterIndex,
                      onSelected: (i) =>
                          setState(() => _selectedFilterIndex = i),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (widget.payload.isVideo &&
                      _isVideoInitialized &&
                      _videoController != null) ...[
                    VideoTrimPlaybackBar(
                      controller: _videoController!,
                      trimStart: _trimStart,
                      trimEnd: _trimEnd,
                      showTrimHandles: _showTrimHandles,
                      onTrimStartChanged: (d) =>
                          setState(() => _trimStart = d),
                      onTrimEndChanged: (d) => setState(() => _trimEnd = d),
                    ),
                    const SizedBox(height: 6),
                  ],
                  EditBottomBar(
                    isExporting: _isExporting,
                    onNext: _onNext,
                  ),
                ],
              ),
            ),

          // 4. Full-screen text overlay editor
          if (_isEditingCaption)
            Positioned.fill(
              child: EditCaptionOverlay(
                caption: _draftCaption,
                backgroundColor: _draftColor,
                styleMode: _draftStyle,
                fontStyle: _draftFont,
                textAlign: _draftAlign,
                onCaptionChanged: (v) => setState(() => _draftCaption = v),
                onColorChanged: (c) => setState(() => _draftColor = c),
                onStyleChanged: (s) => setState(() => _draftStyle = s),
                onFontChanged: (f) => setState(() => _draftFont = f),
                onAlignChanged: (a) => setState(() => _draftAlign = a),
                onDismiss: _commitCaptionEditor,
              ),
            ),

          if (_isExporting)
            const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
        ],
      ),
    );
  }

  Widget _buildMediaContent() {
    if (kIsWeb) {
      return const Text(
        'Preview unavailable on web',
        style: TextStyle(color: Colors.white70),
      );
    }
    if (widget.payload.isVideo) {
      if (_isVideoInitialized && _videoController != null) {
        return AspectRatio(
          aspectRatio: _videoController!.value.aspectRatio,
          child: VideoPlayer(_videoController!),
        );
      }
      return const CircularProgressIndicator(color: Colors.white);
    }
    if (_currentMediaPath != null) {
      return Image.file(
        File(_currentMediaPath!),
        fit: BoxFit.contain,
        width: double.infinity,
        height: double.infinity,
      );
    }
    return const SizedBox.shrink();
  }
}
