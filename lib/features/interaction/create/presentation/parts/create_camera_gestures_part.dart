part of '../create_screen.dart';

extension _CreateCameraGesturesPart on _CreateScreenState {
  double get _normalizedExposure {
    if (_currentExposureOffset >= 0) {
      return _maxExposureOffset > 0
          ? (_currentExposureOffset / _maxExposureOffset).clamp(0.0, 1.0)
          : 0.0;
    }
    return _minExposureOffset < 0
        ? -(_currentExposureOffset / _minExposureOffset).clamp(0.0, 1.0)
        : 0.0;
  }

  void _cycleZoomPreset() async {
    if (!_isCameraInitialized || _cameraController == null) return;
    HapticFeedback.selectionClick();

    double nextZoom;
    if (_currentZoom < 1.0) {
      nextZoom = 1.0;
    } else if (_currentZoom >= 1.0 && _currentZoom < 2.0 && _maxZoom >= 2.0) {
      nextZoom = 2.0;
    } else if (_minZoom <= 0.6 && _currentZoom >= 2.0) {
      nextZoom = 0.5;
    } else {
      nextZoom = 1.0;
    }

    final target = nextZoom.clamp(_minZoom, _maxZoom);
    _updateState(() {
      _currentZoom = target;
      _showZoomBadge = true;
    });

    try {
      await _cameraController!.setZoomLevel(target);
    } catch (_) {}

    _zoomBadgeTimer?.cancel();
    _zoomBadgeTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) _updateState(() => _showZoomBadge = false);
    });
  }

  void _restartFocusFadeTimer() {
    _focusTimer?.cancel();
    _focusTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) _updateState(() => _showFocusReticle = false);
    });
  }

  void _onViewfinderTap(TapUpDetails details, BoxConstraints constraints) {
    final ctrl = _cameraController;
    if (ctrl == null || !_isCameraInitialized) return;
    HapticFeedback.selectionClick();
    final offset = details.localPosition;
    final point = Offset(
      (offset.dx / constraints.maxWidth).clamp(0.0, 1.0),
      (offset.dy / constraints.maxHeight).clamp(0.0, 1.0),
    );
    try {
      ctrl.setFocusMode(FocusMode.auto);
      ctrl.setFocusPoint(point);
    } catch (_) {}
    try {
      ctrl.setExposureMode(ExposureMode.auto);
      ctrl.setExposurePoint(point);
      ctrl.setExposureOffset(0.0);
    } catch (_) {}
    _updateState(() {
      _focusPoint = offset;
      _currentExposureOffset = 0.0;
      _showFocusReticle = true;
    });
    _restartFocusFadeTimer();
  }

  void _onScaleStart(ScaleStartDetails details) {
    _baseScale = _currentZoom;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final ctrl = _cameraController;
    if (ctrl == null || !_isCameraInitialized) return;

    // Single-finger vertical drag while reticle is visible -> adjust brightness/exposure
    if (details.pointerCount == 1 && _showFocusReticle) {
      final range = (_maxExposureOffset - _minExposureOffset).abs();
      if (range <= 0) return;
      final deltaEv = (-details.focalPointDelta.dy / 160.0) * (range / 2.0);
      final nextEv = (_currentExposureOffset + deltaEv)
          .clamp(_minExposureOffset, _maxExposureOffset);
      if ((nextEv - _currentExposureOffset).abs() >= 0.01) {
        _currentExposureOffset = nextEv;
        try {
          ctrl.setExposureOffset(nextEv);
        } catch (_) {}
        _updateState(() {});
        _restartFocusFadeTimer();
      }
      return;
    }

    // Two-finger pinch -> smooth optical/digital zoom
    if (details.pointerCount >= 2) {
      final newZoom = (_baseScale * details.scale).clamp(_minZoom, _maxZoom);
      if ((newZoom - _currentZoom).abs() >= 0.02) {
        _currentZoom = newZoom;
        try {
          ctrl.setZoomLevel(newZoom);
        } catch (_) {}
        _updateState(() => _showZoomBadge = true);
        _zoomBadgeTimer?.cancel();
        _zoomBadgeTimer = Timer(const Duration(milliseconds: 1200), () {
          if (mounted) _updateState(() => _showZoomBadge = false);
        });
      }
    }
  }
}
