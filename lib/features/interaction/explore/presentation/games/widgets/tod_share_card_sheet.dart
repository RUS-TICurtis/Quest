import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:quest/core/services/share/app_share_bridge.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/in_app_share_sheet.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';

/// Share sheet for a Truth or Dare round with Copy Link, in-app Story, and
/// external app picker (`AppShareBridge.shareOutbound`) with PNG card preview.
/// Renders as a centered dialog (`maxWidth: 420`) on desktop (`>= 768px`).
class TodShareCardSheet extends StatefulWidget {
  final bool isTruth;
  final String prompt;
  final String shareLink;

  const TodShareCardSheet({
    super.key,
    required this.isTruth,
    required this.prompt,
    required this.shareLink,
  });

  static Future<void> show({
    required BuildContext context,
    required bool isTruth,
    required String prompt,
    required String shareLink,
  }) {
    HapticFeedback.lightImpact();
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    if (isDesktop) {
      return showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: TodShareCardSheet(
              isTruth: isTruth,
              prompt: prompt,
              shareLink: shareLink,
            ),
          ),
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TodShareCardSheet(
        isTruth: isTruth,
        prompt: prompt,
        shareLink: shareLink,
      ),
    );
  }

  @override
  State<TodShareCardSheet> createState() => _TodShareCardSheetState();
}

class _TodShareCardSheetState extends State<TodShareCardSheet> {
  final GlobalKey _cardKey = GlobalKey();
  bool _sharing = false;

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: widget.shareLink));
    HapticFeedback.lightImpact();
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Link copied')),
    );
  }

  Future<String?> _renderCardPng() async {
    if (kIsWeb) return null;
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;
    final tempDir = await getTemporaryDirectory();
    final file = File(
      '${tempDir.path}/quest_tod_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(byteData.buffer.asUint8List());
    return file.path;
  }

  Future<void> _sendInQuest() async {
    HapticFeedback.selectionClick();
    final parentCtx = context;
    Navigator.of(parentCtx).pop();
    await InAppShareSheet.show(
      context: parentCtx,
      title: widget.isTruth ? 'Truth' : 'Dare',
      subtitle: widget.prompt,
      shareUrl: widget.shareLink,
      authorName: 'Truth or Dare',
    );
  }

  Future<void> _shareToStory() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    HapticFeedback.selectionClick();
    try {
      final pngPath = await _renderCardPng();
      if (!mounted) return;
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      if (pngPath != null) {
        router.push(
          '/edit-media',
          extra: CreateSubmissionPayload(
            mediaType: CreateMediaType.image,
            mediaPath: pngPath,
            bottomCaption: widget.shareLink,
          ),
        );
      } else {
        router.push('/create-story');
      }
    } catch (e) {
      debugPrint('[TodShareCardSheet] Story export error: $e');
      if (mounted) {
        Navigator.of(context).pop();
        context.push('/create-story');
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _shareExternal() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    HapticFeedback.mediumImpact();

    try {
      final pngPath = await _renderCardPng();
      final filePaths = pngPath != null ? <String>[pngPath] : <String>[];

      final shared = await AppShareBridge.shareOutbound(
        title: 'Truth or Dare',
        text:
            '${widget.isTruth ? 'Truth' : 'Dare'}: ${widget.prompt}\n${widget.shareLink}',
        filePaths: filePaths,
        mimeType: filePaths.isNotEmpty ? 'image/png' : 'text/plain',
      );
      if (!mounted) return;
      if (shared) {
        Navigator.of(context).pop();
      } else {
        await _copyLink();
      }
    } catch (e) {
      debugPrint('[TodShareCardSheet] Share error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't share card. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    final gradientColors = widget.isTruth
        ? [colors.questBlue, const Color(0xFF4F46E5)]
        : [colors.crimson, const Color(0xFFFF6B35)];

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: isDesktop
            ? BorderRadius.circular(18)
            : const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.border),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isDesktop)
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.textMuted.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                RepaintBoundary(
                  key: _cardKey,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: gradientColors,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.isTruth ? 'TRUTH' : 'DARE',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            widget.prompt,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(LucideIcons.send, color: colors.questBlue),
                  title: Text(
                    'Send in Quest',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: _sendInQuest,
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(LucideIcons.link, color: colors.questBlue),
                  title: Text(
                    'Copy link',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: _copyLink,
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(LucideIcons.sparkles, color: colors.crimson),
                  title: Text(
                    'Share to Story',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: _shareToStory,
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(LucideIcons.share2, color: colors.textPrimary),
                  title: Text(
                    _sharing ? 'Sharing...' : 'More apps',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: _sharing ? null : _shareExternal,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
