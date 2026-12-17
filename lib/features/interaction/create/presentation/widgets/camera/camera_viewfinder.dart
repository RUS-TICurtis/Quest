import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class CameraViewfinder extends StatelessWidget {
  final String? cameraErrorMessage;
  final bool isCameraInitialized;
  final CameraController? cameraController;
  final VoidCallback onRetryCamera;
  final VoidCallback onOpenGallery;
  final double? targetRatio;
  final bool showFocusReticle;
  final Offset? focusPoint;
  final bool showZoomBadge;
  final double currentZoom;
  final void Function(TapDownDetails details, BoxConstraints constraints) onTapDown;
  final void Function(ScaleStartDetails details) onScaleStart;
  final void Function(ScaleUpdateDetails details) onScaleUpdate;

  const CameraViewfinder({
    super.key,
    required this.cameraErrorMessage,
    required this.isCameraInitialized,
    required this.cameraController,
    required this.onRetryCamera,
    required this.onOpenGallery,
    required this.targetRatio,
    required this.showFocusReticle,
    required this.focusPoint,
    required this.showZoomBadge,
    required this.currentZoom,
    required this.onTapDown,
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

    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => onTapDown(details, constraints),
          onScaleStart: onScaleStart,
          onScaleUpdate: onScaleUpdate,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: _buildAspectFramedPreview(cameraController!, targetRatio),
              ),
              if (showFocusReticle && focusPoint != null)
                Positioned(
                  left: focusPoint!.dx - 32,
                  top: focusPoint!.dy - 32,
                  child: IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 1.35, end: 1.0),
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutBack,
                      builder: (context, scale, child) {
                        return Transform.scale(
                          scale: scale,
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.rectangle,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: context.colors.gold,
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: context.colors.gold
                                      .withValues(alpha: 0.35),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                            child: Center(
                              child: Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: context.colors.gold,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              if (showZoomBadge)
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

  Widget _buildAspectFramedPreview(CameraController controller, double? ratio) {
    final preview = FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: controller.value.previewSize?.height ?? 1,
        height: controller.value.previewSize?.width ?? 1,
        child: CameraPreview(controller),
      ),
    );

    if (ratio == null) {
      return preview;
    }

    return Container(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: ratio,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: preview,
          ),
        ),
      ),
    );
  }
}
