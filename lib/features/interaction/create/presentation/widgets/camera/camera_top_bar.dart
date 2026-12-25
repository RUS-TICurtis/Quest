import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';

class CameraTopBar extends StatelessWidget {
  final VoidCallback onDismiss;
  final bool isRecording;
  final String recordingText;
  final bool isPostEditor;

  const CameraTopBar({
    super.key,
    required this.onDismiss,
    required this.isRecording,
    required this.recordingText,
    this.isPostEditor = false,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isPostEditor ? 26 : 16,
            vertical: isPostEditor ? 18 : 8,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Close 'X' Circular Button
              GestureDetector(
                onTap: onDismiss,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.x,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),

              // Center: Recording timer pill when actively recording
              if (isRecording)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        recordingText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),

              if (!isPostEditor)
                // Spacer to keep recording indicator centered
                const SizedBox(width: 40),
            ],
          ),
        ),
      ),
    );
  }
}
