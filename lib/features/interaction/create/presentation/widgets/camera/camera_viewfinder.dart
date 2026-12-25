import 'dart:io' show Platform;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/create/presentation/widgets/camera/camera_focus_exposure_overlay.dart';

class CameraViewfinder extends StatelessWidget {
  final String? cameraErrorMessage;
  final bool isCameraInitialized;
  final CameraController? cameraController;
  final bool isPermanentlyDenied;
  final VoidCallback? onOpenSettings;
  final VoidCallback onRetryCamera;
  final VoidCallback onOpenGallery;
  final double? targetRatio;
  final bool showFocusReticle;
  final Offset? focusPoint;
  final double normalizedExposure;
  final bool showZoomBadge;
  final double currentZoom;
  final void Function(TapUpDetails details, BoxConstraints constraints) onTapUp;
  final VoidCallback? onDoubleTap;
  final void Function(ScaleStartDetails details) onScaleStart;
  final void Function(ScaleUpdateDetails details) onScaleUpdate;

  const CameraViewfinder({
    super.key,
    required this.cameraErrorMessage,
    required this.isCameraInitialized,
    required this.cameraController,
    this.isPermanentlyDenied = false,
    this.onOpenSettings,
    required this.onRetryCamera,
    required this.onOpenGallery,
    required this.targetRatio,
    required this.showFocusReticle,
    required this.focusPoint,
    this.normalizedExposure = 0.0,
    required this.showZoomBadge,
    required this.currentZoom,
    required this.onTapUp,
    this.onDoubleTap,
    required this.onScaleStart,
    required this.onScaleUpdate,
  });

  @override
  Widget build(BuildContext context) {
    if (cameraErrorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  LucideIcons.videoOff,
                  size: 48,
                  color: context.colors.questBlue,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Camera Access Needed',
                style: TextStyle(
                  color: context.colors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                cameraErrorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.colors.textMuted,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  if (isPermanentlyDenied && onOpenSettings != null)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.textPrimary,
                        side: BorderSide(color: context.colors.border),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      onPressed: onOpenSettings,
                      icon: const Icon(LucideIcons.settings, size: 18),
                      label: const Text('Open Settings'),
                    )
                  else
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.textPrimary,
                        side: BorderSide(color: context.colors.border),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        onRetryCamera();
                      },
                      icon: const Icon(LucideIcons.refreshCw, size: 18),
                      label: const Text('Try Again'),
                    ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.colors.questBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    onPressed: onOpenGallery,
                    icon: const Icon(LucideIcons.images, size: 18),
                    label: const Text('Open Gallery'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (!isCameraInitialized || cameraController == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    final isDesktop =
        !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: isDesktop ? null : (details) => onTapUp(details, constraints),
          onDoubleTap: isDesktop ? null : onDoubleTap,
          onScaleStart: isDesktop ? null : onScaleStart,
          onScaleUpdate: isDesktop ? null : onScaleUpdate,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: _buildAspectFramedPreview(
                  context,
                  cameraController!,
                  targetRatio,
                  isDesktop: isDesktop,
                ),
              ),
              if (!isDesktop)
                CameraFocusExposureOverlay(
                  focusPoint: focusPoint,
                  visible: showFocusReticle,
                  normalizedExposure: normalizedExposure,
                  viewportSize: viewportSize,
                ),
              if (!isDesktop && showZoomBadge)
                Positioned(
                  top: 100,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: showZoomBadge ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            '${currentZoom.toStringAsFixed(1)}x',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAspectFramedPreview(
    BuildContext context,
    CameraController controller,
    double? ratio, {
    required bool isDesktop,
  }) {
    final rawSize = controller.value.previewSize;
    final isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;

    // Mobile portrait sensors report landscape dimensions rotated 90°;
    // desktop webcams and landscape mobile already match display orientation.
    final double previewWidth;
    final double previewHeight;
    if (rawSize == null || rawSize.width <= 0 || rawSize.height <= 0) {
      previewWidth = isDesktop ? 16 : 9;
      previewHeight = isDesktop ? 9 : 16;
    } else if (!isDesktop && isPortrait && rawSize.width > rawSize.height) {
      previewWidth = rawSize.height;
      previewHeight = rawSize.width;
    } else {
      previewWidth = rawSize.width;
      previewHeight = rawSize.height;
    }

    final sensorAspectRatio = previewWidth / previewHeight;

    Widget cameraFeed = SizedBox(
      width: previewWidth,
      height: previewHeight,
      child: CameraPreview(controller),
    );

    // Mirror desktop webcams naturally (like FaceTime / Snap)
    if (isDesktop) {
      cameraFeed = Transform.flip(flipX: true, child: cameraFeed);
    }

    // Desktop native-aspect centered preview when "Full" (ratio == null)
    if (isDesktop && ratio == null) {
      return Container(
        color: Colors.black,
        child: Center(
          child: AspectRatio(
            aspectRatio: sensorAspectRatio,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: FittedBox(
                fit: BoxFit.contain,
                child: cameraFeed,
              ),
            ),
          ),
        ),
      );
    }

    final coverPreview = ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: cameraFeed,
      ),
    );

    if (ratio == null) {
      return coverPreview;
    }

    return Container(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: ratio,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: coverPreview,
          ),
        ),
      ),
    );
  }
}
