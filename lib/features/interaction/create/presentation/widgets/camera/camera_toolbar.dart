import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class CameraToolbar extends StatelessWidget {
  final VoidCallback onSwitchCamera;
  final int timerSeconds;
  final VoidCallback onCycleTimer;
  final int maxRecordingSeconds;
  final VoidCallback onToggleDuration;
  final String aspectRatioLabel;
  final bool isAspectRatioDefault;
  final VoidCallback onCycleAspectRatio;
  final double currentZoom;
  final VoidCallback onCycleZoom;
  final bool isToolbarExpanded;
  final VoidCallback onToggleToolbarExpanded;
  final FlashMode flashMode;
  final VoidCallback onToggleFlash;
  final bool canFlipCamera;
  final bool supportsHardwareControls;

  const CameraToolbar({
    super.key,
    required this.onSwitchCamera,
    required this.timerSeconds,
    required this.onCycleTimer,
    required this.maxRecordingSeconds,
    required this.onToggleDuration,
    required this.aspectRatioLabel,
    required this.isAspectRatioDefault,
    required this.onCycleAspectRatio,
    required this.currentZoom,
    required this.onCycleZoom,
    required this.isToolbarExpanded,
    required this.onToggleToolbarExpanded,
    required this.flashMode,
    required this.onToggleFlash,
    this.canFlipCamera = true,
    this.supportsHardwareControls = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Flip Camera (hidden on desktop or single-camera devices)
          if (canFlipCamera) ...[
            _buildToolbarIcon(
              icon: LucideIcons.refreshCw,
              onTap: onSwitchCamera,
              tooltip: 'Flip Camera',
            ),
            const SizedBox(height: 14),
          ],

          // Timer (Off, 3s, 10s)
          _buildToolbarIcon(
            icon: timerSeconds == 0
                ? LucideIcons.timer
                : LucideIcons.timer,
            badgeText: timerSeconds > 0 ? '${timerSeconds}s' : null,
            onTap: onCycleTimer,
            tooltip: 'Timer',
          ),
          const SizedBox(height: 14),

          // Speed / Duration Toggle (15s vs 60s)
          GestureDetector(
            onTap: onToggleDuration,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  '${maxRecordingSeconds}s',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Aspect Ratio Picker Toggle (4:5 default, 9:16, 1:1, Full)
          GestureDetector(
            onTap: onCycleAspectRatio,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isAspectRatioDefault
                    ? context.colors.questBlue.withValues(alpha: 0.35)
                    : Colors.white.withValues(alpha: 0.1),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isAspectRatioDefault
                      ? context.colors.questBlue
                      : Colors.white24,
                  width: 1,
                ),
              ),
              child: Center(
                child: Text(
                  aspectRatioLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
          // Zoom & Flash (mobile hardware controls only)
          if (supportsHardwareControls) ...[
            const SizedBox(height: 14),
            GestureDetector(
              onTap: onCycleZoom,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '${currentZoom.toStringAsFixed(currentZoom % 1 == 0 ? 0 : 1)}x',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: onToggleToolbarExpanded,
              child: Icon(
                isToolbarExpanded
                    ? LucideIcons.chevronUp
                    : LucideIcons.chevronDown,
                color: Colors.white70,
                size: 22,
              ),
            ),
            if (isToolbarExpanded) ...[
              const SizedBox(height: 12),
              _buildToolbarIcon(
                icon: flashMode == FlashMode.torch
                    ? LucideIcons.zap
                    : flashMode == FlashMode.auto
                        ? LucideIcons.zap
                        : LucideIcons.zapOff,
                color: flashMode != FlashMode.off
                    ? AppColors.gold
                    : Colors.white,
                onTap: onToggleFlash,
                tooltip: 'Flash',
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildToolbarIcon({
    required IconData icon,
    required VoidCallback onTap,
    String? tooltip,
    Color? color,
    String? badgeText,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            icon,
            color: color ?? Colors.white,
            size: 23,
          ),
          if (badgeText != null)
            Positioned(
              right: -8,
              top: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
