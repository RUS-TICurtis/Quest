part of '../media_edit_preview_screen.dart';

extension _MediaEditExportPart on _MediaEditPreviewScreenState {
  Future<void> _onNext() async {
    if (_isExporting) return;
    _setExporting(true);

    String? burnedPath;
    Uint8List? burnedBytes;
    final needsBurnIn = widget.payload.isImage &&
        (_overlayItems.isNotEmpty ||
            _strokes.isNotEmpty ||
            _selectedFilterIndex != 0);

    if (needsBurnIn) {
      final result = await MediaBurnInExporter.exportRepaintBoundary(
        _canvasRepaintKey,
        previousTempPath: _lastBurnedTempPath,
      );
      burnedPath = result.path;
      burnedBytes = result.bytes;
      _lastBurnedTempPath = burnedPath;
    }

    if (!mounted) return;
    _setExporting(false);

    final captions = _overlayItems
        .where((e) => e.type == MediaOverlayType.caption)
        .map((e) => e.text)
        .toList();
    final stickers = _overlayItems
        .where((e) => e.type == MediaOverlayType.sticker)
        .map((e) => e.text)
        .toList();

    final usePreCompressed = widget.payload.isVideo &&
        !_hasTrimEdits &&
        _preCompressedPath != null &&
        _preCompressedForHd == _isHd;
    final activeDuration = _trimEnd > _trimStart
        ? _trimEnd - _trimStart
        : (_videoController?.value.duration ?? Duration.zero);
    final estimatedBytes = widget.payload.isVideo
        ? (usePreCompressed
            ? _preCompressedSizeBytes
            : VideoCompressionEstimator.estimateBytes(
                duration: activeDuration,
                isHd: _isHd,
                sourceBytes: _sourceFileSizeBytes,
              ))
        : null;

    final updatedPayload = widget.payload.copyWith(
      mediaPath: usePreCompressed ? _preCompressedPath : _currentMediaPath,
      burnedMediaPath: burnedPath,
      burnedMediaBytes: burnedBytes,
      clearBurnedMedia: !needsBurnIn,
      overlayCaption: captions.isNotEmpty ? captions.join(' ') : null,
      overlayColor: _draftColor,
      stickers: stickers,
      overlayItems: List.unmodifiable(_overlayItems),
      isMuted: _isMuted,
      trimStartMs: _hasTrimEdits ? _trimStart.inMilliseconds : null,
      trimEndMs: _hasTrimEdits ? _trimEnd.inMilliseconds : null,
      clearTrim: !_hasTrimEdits,
      isHd: _isHd,
      compressedSizeBytes: estimatedBytes,
    );
    context.push('/share-experience', extra: updatedPayload);
  }

  Future<void> _onDiscard() async {
    if (_hasVisualEdits || _hasTrimEdits) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.grey[900],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Discard edits?',
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            'Going back will clear your edits on this media.',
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
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text(
                'Discard',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    if (mounted) context.pop();
  }
}
