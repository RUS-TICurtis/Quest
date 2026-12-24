import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/media/media_purpose.dart';
import 'package:quest/core/media/media_service_gateway.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/utils/inline_markdown_editing_controller.dart';
import 'package:quest/features/interaction/create/data/background_upload_queue.dart';
import 'package:quest/features/interaction/create/data/media_burn_in_exporter.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import 'widgets/edit/caption_snap_guides.dart';
import 'widgets/edit/draggable_media_overlay.dart';
import 'widgets/edit/edit_bottom_bar.dart';
import 'widgets/edit/edit_caption_overlay.dart';
import 'widgets/edit/edit_drawing_layer.dart';
import 'widgets/edit/edit_filter_strip.dart';
import 'widgets/edit/edit_sticker_drawer.dart';
import 'widgets/edit/edit_top_bar.dart';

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

class _MediaEditPreviewScreenState extends ConsumerState<MediaEditPreviewScreen> {
  final GlobalKey _canvasRepaintKey = GlobalKey();
  final ValueNotifier<SnapGuideState> _snapGuidesNotifier =
      ValueNotifier<SnapGuideState>(SnapGuideState.none);
  final ValueNotifier<({bool dragging, bool overTrash})> _dragStateNotifier =
      ValueNotifier<({bool dragging, bool overTrash})>(
    (dragging: false, overTrash: false),
  );

  VideoPlayerController? _videoController;
  bool _isVideoInitialized = false;
  bool _isMuted = false;
  bool _isExporting = false;
  String? _lastBurnedTempPath;

  String _caption = '';
  Color _captionColor = Colors.black87;
  CaptionStyleMode _captionStyleMode = CaptionStyleMode.solidPill;
  CaptionFontStyle _captionFontStyle = CaptionFontStyle.sans;
  TextAlign _captionTextAlign = TextAlign.center;
  bool _isEditingCaption = false;
  String? _editingOverlayId;
  bool _isDrawingMode = false;
  bool _showFilters = false;
  int _selectedFilterIndex = 0;
  Color _drawColor = Colors.white;
  double _drawStrokeWidth = 6.0;
  final List<MediaDrawingStroke> _strokes = [];
  MediaDrawingStroke? _activeStroke;
  final List<MediaOverlayItem> _overlayItems = [];
  late final InlineMarkdownEditingController _bottomCaptionController;

  bool get _hasVisualEdits =>
      _overlayItems.isNotEmpty || _strokes.isNotEmpty || _selectedFilterIndex != 0;

  @override
  void initState() {
    super.initState();
    _caption = widget.payload.overlayCaption ?? '';
    _captionColor = widget.payload.overlayColor ?? Colors.black87;
    _isMuted = widget.payload.isMuted;
    _lastBurnedTempPath = widget.payload.burnedMediaPath;
    _bottomCaptionController = InlineMarkdownEditingController(
      text: widget.payload.bottomCaption ?? '',
    );

    if (widget.payload.overlayItems.isNotEmpty) {
      _overlayItems.addAll(widget.payload.overlayItems);
    } else {
      if (_caption.isNotEmpty) {
        _overlayItems.add(
          MediaOverlayItem(
            id: 'cap_init',
            type: MediaOverlayType.caption,
            text: _caption,
            y: 0.72,
            color: _captionColor,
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

    if (widget.payload.isVideo && widget.payload.mediaPath != null && !kIsWeb) {
      _initVideo(widget.payload.mediaPath!);
    }
  }

  Future<void> _initVideo(String path) async {
    try {
      final file = File(path);
      _videoController = VideoPlayerController.file(file);
      await _videoController!.initialize();
      _videoController!.setLooping(true);
      _videoController!.setVolume(_isMuted ? 0.0 : 1.0);
      await _videoController!.play();
      if (mounted) setState(() => _isVideoInitialized = true);
    } catch (e) {
      debugPrint('[MediaEditPreviewScreen] Video init error: $e');
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _bottomCaptionController.dispose();
    _snapGuidesNotifier.dispose();
    _dragStateNotifier.dispose();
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
      _editingOverlayId = existing?.id;
      _caption = existing?.text ?? '';
      _captionColor = existing?.color ?? _captionColor;
      _captionStyleMode = existing?.styleMode ?? _captionStyleMode;
      _captionFontStyle = existing?.fontStyle ?? _captionFontStyle;
      _captionTextAlign = existing?.textAlign ?? _captionTextAlign;
      _isEditingCaption = true;
    });
  }

  void _commitCaptionEdit() {
    final trimmed = _caption.trim();
    setState(() {
      if (_editingOverlayId != null) {
        final idx = _overlayItems.indexWhere((e) => e.id == _editingOverlayId);
        if (idx != -1) {
          if (trimmed.isEmpty) {
            _overlayItems.removeAt(idx);
          } else {
            final isClassic = _captionStyleMode == CaptionStyleMode.classicBar;
            _overlayItems[idx] = _overlayItems[idx].copyWith(
              text: trimmed,
              color: _captionColor,
              styleMode: _captionStyleMode,
              fontStyle: _captionFontStyle,
              textAlign: _captionTextAlign,
              x: isClassic ? 0.5 : null,
              scale: isClassic ? 1.0 : null,
              rotation: isClassic ? 0.0 : null,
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
            y: 0.68,
            color: _captionColor,
            styleMode: _captionStyleMode,
            fontStyle: _captionFontStyle,
            textAlign: _captionTextAlign,
          ),
        );
      }
      _editingOverlayId = null;
      _isEditingCaption = false;
    });
  }

  Future<void> _onQuickStory() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    String? burnedPath;
    Uint8List? burnedBytes;
    if (widget.payload.isImage && _hasVisualEdits) {
      final result = await MediaBurnInExporter.exportRepaintBoundary(
        _canvasRepaintKey,
        previousTempPath: _lastBurnedTempPath,
      );
      burnedPath = result.path;
      burnedBytes = result.bytes;
      _lastBurnedTempPath = burnedPath;
    }

    if (!mounted) return;
    final caption = _bottomCaptionController.text.trim();
    final mediaPath = widget.payload.mediaPath;
    final isVideo = widget.payload.isVideo;
    final overlays = List<MediaOverlayItem>.unmodifiable(_overlayItems);
    final queue = ref.read(backgroundUploadQueueProvider.notifier);
    final storiesNotifier = ref.read(storiesProvider.notifier);

    // Pop back to live camera immediately (<100ms perceived speed)
    context.pop();

    queue.enqueue(
      label: 'Sending to My Story...',
      tempExportPath: burnedPath,
      task: () async {
        String? uploadedUrl;
        String? muxPlaybackId;
        if (burnedBytes != null && burnedBytes.isNotEmpty) {
          uploadedUrl = await MediaServiceGateway.uploadImageBytes(
            burnedBytes,
            MediaPurpose.feed,
          );
        } else if (mediaPath != null && mediaPath.isNotEmpty) {
          final file = File(mediaPath);
          if (isVideo) {
            final res = await MediaServiceGateway.uploadVideo(
              file,
              MediaPurpose.feed,
            );
            if (res != null) {
              if (res.usedFallback) {
                uploadedUrl = res.url;
              } else {
                muxPlaybackId = res.url;
              }
            }
          } else {
            uploadedUrl = await MediaServiceGateway.uploadImage(
              file,
              MediaPurpose.feed,
            );
          }
        }
        final userId = Supabase.instance.client.auth.currentUser?.id;
        await storiesNotifier.addStory(
          StoryItem(
            id: 'tmp_${DateTime.now().millisecondsSinceEpoch}',
            authorId: userId,
            authorName: 'You',
            communityName: 'Quest',
            caption: caption,
            createdAt: DateTime.now(),
            content: isVideo ? null : uploadedUrl,
            videoUrl: isVideo ? uploadedUrl : null,
            muxPlaybackId: muxPlaybackId,
            isMe: true,
            overlayItems: overlays,
            mediaType: isVideo ? StoryMediaType.video : StoryMediaType.image,
          ),
        );
      },
    );
  }

  Future<void> _onNext() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    String? burnedPath;
    Uint8List? burnedBytes;
    if (widget.payload.isImage && _hasVisualEdits) {
      final result = await MediaBurnInExporter.exportRepaintBoundary(
        _canvasRepaintKey,
        previousTempPath: _lastBurnedTempPath,
      );
      burnedPath = result.path;
      burnedBytes = result.bytes;
      _lastBurnedTempPath = burnedPath;
    }

    if (!mounted) return;
    setState(() => _isExporting = false);

    final captions = _overlayItems
        .where((e) => e.type == MediaOverlayType.caption)
        .map((e) => e.text)
        .toList();
    final stickers = _overlayItems
        .where((e) => e.type == MediaOverlayType.sticker)
        .map((e) => e.text)
        .toList();

    final bottomCaption = _bottomCaptionController.text.trim();
    final updatedPayload = widget.payload.copyWith(
      burnedMediaPath: burnedPath,
      burnedMediaBytes: burnedBytes,
      clearBurnedMedia: !widget.payload.isImage || !_hasVisualEdits,
      overlayCaption: captions.isNotEmpty ? captions.join(' ') : null,
      bottomCaption: bottomCaption.isNotEmpty ? bottomCaption : null,
      overlayColor: _captionColor,
      stickers: stickers,
      overlayItems: List.unmodifiable(_overlayItems),
      isMuted: _isMuted,
    );
    context.push('/share-experience', extra: updatedPayload);
  }

  Future<void> _onDiscard() async {
    if (_hasVisualEdits) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.grey[900],
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text(
            'Discard edits?',
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            'If you go back now, you will lose your caption and stickers.',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text(
                'Keep Editing',
                style: TextStyle(color: Colors.white70),
              ),
            ),
            ElevatedButton(
              style:
                  ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('Discard', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final mediaPath = widget.payload.mediaPath;

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1 & 2. Clean Burn-In RepaintBoundary (Media + Overlays ONLY)
          RepaintBoundary(
            key: _canvasRepaintKey,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onTap: () {
                    if (_isEditingCaption) {
                      _commitCaptionEdit();
                    } else if (_videoController != null) {
                      if (_videoController!.value.isPlaying) {
                        _videoController!.pause();
                      } else {
                        _videoController!.play();
                      }
                    }
                  },
                  child: Center(
                    child: MediaColorFilterPreset.presets[_selectedFilterIndex].apply(
                      widget.payload.isVideo
                          ? (_isVideoInitialized && _videoController != null)
                              ? AspectRatio(
                                  aspectRatio:
                                      _videoController!.value.aspectRatio,
                                  child: VideoPlayer(_videoController!),
                                )
                              : const CircularProgressIndicator(
                                  color: Colors.white,
                                )
                          : (mediaPath != null)
                              ? (kIsWeb
                                  ? Image.network(
                                      mediaPath,
                                      fit: BoxFit.contain,
                                      width: double.infinity,
                                      height: double.infinity,
                                    )
                                  : Image.file(
                                      File(mediaPath),
                                      fit: BoxFit.contain,
                                      width: double.infinity,
                                      height: double.infinity,
                                    ))
                              : const SizedBox.shrink(),
                    ),
                  ),
                ),

                // Freehand Drawing Layer (inside RepaintBoundary for burn-in)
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
                              snapGuidesNotifier: _snapGuidesNotifier,
                              onChanged: (updated) {
                                final idx = _overlayItems
                                    .indexWhere((e) => e.id == updated.id);
                                if (idx != -1) _overlayItems[idx] = updated;
                              },
                              onTap: item.type == MediaOverlayType.caption
                                  ? () => _openCaptionEditor(existing: item)
                                  : null,
                              onDoubleTap: item.type == MediaOverlayType.caption
                                  ? () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        final idx = _overlayItems.indexWhere(
                                            (e) => e.id == item.id);
                                        if (idx != -1) {
                                          final nextMode =
                                              _overlayItems[idx].styleMode.next;
                                          final isClassic = nextMode ==
                                              CaptionStyleMode.classicBar;
                                          _overlayItems[idx] =
                                              _overlayItems[idx].copyWith(
                                            styleMode: nextMode,
                                            x: isClassic ? 0.5 : null,
                                            scale: isClassic ? 1.0 : null,
                                            rotation: isClassic ? 0.0 : null,
                                          );
                                        }
                                      });
                                    }
                                  : null,
                              onDragStateChanged: (dragging, overTrash) {
                                _dragStateNotifier.value = (
                                  dragging: dragging,
                                  overTrash: overTrash,
                                );
                              },
                              onDelete: () {
                                setState(() {
                                  _overlayItems
                                      .removeWhere((e) => e.id == item.id);
                                });
                              },
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

          // 3. Magnetic Center Snap Guides (excluded from burn-in)
          Positioned.fill(
            child: CaptionSnapGuides(notifier: _snapGuidesNotifier),
          ),

          // 4. Drag-to-Delete Trash Zone + Top/Bottom Chrome via ValueNotifier
          ValueListenableBuilder<({bool dragging, bool overTrash})>(
            valueListenable: _dragStateNotifier,
            builder: (context, dragState, _) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (dragState.dragging && !_isEditingCaption)
                    Positioned(
                      bottom: 36,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: dragState.overTrash ? 64 : 52,
                          height: dragState.overTrash ? 64 : 52,
                          decoration: BoxDecoration(
                            color: dragState.overTrash
                                ? Colors.redAccent
                                : Colors.black54,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white70,
                              width: 1.5,
                            ),
                          ),
                          child: const Icon(
                            LucideIcons.trash2,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  if (!_isEditingCaption && !_isDrawingMode && !dragState.dragging)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: EditTopBar(
                        isVideo: widget.payload.isVideo,
                        isMuted: _isMuted,
                        isCaptionActive: _overlayItems
                            .any((e) => e.type == MediaOverlayType.caption),
                        isDrawingActive: _strokes.isNotEmpty,
                        isFilterActive: _showFilters || _selectedFilterIndex != 0,
                        onDiscard: _onDiscard,
                        onToggleMute: _toggleMute,
                        onToggleCaption: () => _openCaptionEditor(),
                        onToggleDrawing: () => setState(() {
                          _isDrawingMode = true;
                          _showFilters = false;
                        }),
                        onToggleFilters: () =>
                            setState(() => _showFilters = !_showFilters),
                        onOpenStickers: () => EditStickerDrawer.show(
                          context,
                          onSelected: _onStickerSelected,
                        ),
                      ),
                    ),
                  if (!_isEditingCaption && !_isDrawingMode && !dragState.dragging)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_showFilters) ...[
                            EditFilterStrip(
                              selectedIndex: _selectedFilterIndex,
                              onSelected: (i) =>
                                  setState(() => _selectedFilterIndex = i),
                            ),
                            const SizedBox(height: 8),
                          ],
                          EditBottomBar(
                            captionController: _bottomCaptionController,
                            onNext: _onNext,
                            onQuickStory: _onQuickStory,
                          ),
                        ],
                      ),
                    ),
                  if (_isDrawingMode)
                    Positioned.fill(
                      child: EditDrawingControls(
                        activeColor: _drawColor,
                        strokeWidth: _drawStrokeWidth,
                        canUndo: _strokes.isNotEmpty,
                        onColorChanged: (c) => setState(() => _drawColor = c),
                        onStrokeWidthChanged: (w) =>
                            setState(() => _drawStrokeWidth = w),
                        onUndo: () {
                          if (_strokes.isNotEmpty) {
                            setState(() => _strokes.removeLast());
                          }
                        },
                        onClear: () => setState(() => _strokes.clear()),
                        onDone: () => setState(() => _isDrawingMode = false),
                      ),
                    ),
                ],
              );
            },
          ),

          // 5. Active Caption Overlay Editor
          if (_isEditingCaption)
            Positioned.fill(
              child: EditCaptionOverlay(
                caption: _caption,
                backgroundColor: _captionColor,
                styleMode: _captionStyleMode,
                fontStyle: _captionFontStyle,
                textAlign: _captionTextAlign,
                onCaptionChanged: (val) => _caption = val,
                onColorChanged: (c) => setState(() => _captionColor = c),
                onStyleChanged: (m) => setState(() => _captionStyleMode = m),
                onFontChanged: (f) => setState(() => _captionFontStyle = f),
                onAlignChanged: (a) => setState(() => _captionTextAlign = a),
                onDismiss: _commitCaptionEdit,
              ),
            ),

          if (_isExporting)
            Container(
              color: Colors.black45,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}
