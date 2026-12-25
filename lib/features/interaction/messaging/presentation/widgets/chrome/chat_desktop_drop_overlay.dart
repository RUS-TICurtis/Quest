import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Telegram / WhatsApp-style desktop file drag-and-drop wrapper for chat rooms.
///
/// When files are dragged over the chat window on Windows/macOS/Linux, renders
/// two frosted Satin-Glass drop zones:
/// - **Top zone**: Send as Media (compressed photos & videos)
/// - **Bottom zone**: Send as File (uncompressed originals, PDFs, APKs, ZIPs)
class ChatDesktopDropOverlay extends StatefulWidget {
  final Widget child;
  final String chatName;
  final bool enabled;
  final void Function(List<File> files, {required bool asFile}) onFilesDropped;

  const ChatDesktopDropOverlay({
    super.key,
    required this.child,
    required this.chatName,
    required this.enabled,
    required this.onFilesDropped,
  });

  static bool get isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  @override
  State<ChatDesktopDropOverlay> createState() => _ChatDesktopDropOverlayState();
}

class _ChatDesktopDropOverlayState extends State<ChatDesktopDropOverlay> {
  bool _isDragging = false;
  bool _hoveringFileZone = false;

  void _updateZoneFromLocalY(double localY, double totalHeight) {
    if (totalHeight <= 0) return;
    final inBottomHalf = localY >= (totalHeight * 0.5);
    if (inBottomHalf != _hoveringFileZone) {
      setState(() => _hoveringFileZone = inBottomHalf);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ChatDesktopDropOverlay.isDesktop || !widget.enabled) {
      return widget.child;
    }

    final colors = context.colors;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalHeight = constraints.maxHeight;
        return DropTarget(
          onDragEntered: (details) {
            setState(() {
              _isDragging = true;
              _hoveringFileZone =
                  totalHeight > 0 && details.localPosition.dy >= totalHeight * 0.5;
            });
          },
          onDragUpdated: (details) {
            _updateZoneFromLocalY(details.localPosition.dy, totalHeight);
          },
          onDragExited: (_) {
            if (_isDragging) {
              setState(() {
                _isDragging = false;
                _hoveringFileZone = false;
              });
            }
          },
          onDragDone: (details) {
            final dropAsFile = _hoveringFileZone;
            setState(() {
              _isDragging = false;
              _hoveringFileZone = false;
            });
            final files = details.files
                .map((xf) => File(xf.path))
                .where((f) => f.existsSync())
                .toList();
            if (files.isNotEmpty) {
              widget.onFilesDropped(files, asFile: dropAsFile);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              if (_isDragging)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      color: colors.background.withValues(alpha: 0.84),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Expanded(
                            child: _DropZoneCard(
                              icon: LucideIcons.image,
                              title: 'Send as Media',
                              subtitle:
                                  'Photos & videos to ${widget.chatName}',
                              isHighlighted: !_hoveringFileZone,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: _DropZoneCard(
                              icon: LucideIcons.fileUp,
                              title: 'Send as File',
                              subtitle:
                                  'Full quality, PDFs, ZIPs, APKs to ${widget.chatName}',
                              isHighlighted: _hoveringFileZone,
                            ),
                          ),
                        ],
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
}

class _DropZoneCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isHighlighted;

  const _DropZoneCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isHighlighted,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      decoration: BoxDecoration(
        color: isHighlighted
            ? colors.questBlue.withValues(alpha: 0.16)
            : colors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isHighlighted
              ? colors.questBlue
              : colors.border.withValues(alpha: 0.7),
          width: isHighlighted ? 2 : 1.2,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: isHighlighted
                  ? colors.questBlue
                  : colors.questBlue.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 24,
              color: isHighlighted ? Colors.white : colors.questBlue,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
