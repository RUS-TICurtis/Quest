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
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_hq_link_parser.dart';

/// Share sheet for a Quest HQ challenge with PNG preview card, Copy link,
/// Share to Story (`/create-story`), and external app picker (`AppShareBridge`).
/// Renders as a centered dialog (`maxWidth: 420`) on desktop (`>= 768px`).
class QuestHqShareSheet extends StatefulWidget {
  final String questText;
  final String category;

  const QuestHqShareSheet({
    super.key,
    required this.questText,
    this.category = 'Quest',
  });

  static Future<void> show({
    required BuildContext context,
    required String questText,
    String category = 'Quest',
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
            child: QuestHqShareSheet(questText: questText, category: category),
          ),
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuestHqShareSheet(questText: questText, category: category),
    );
  }

  @override
  State<QuestHqShareSheet> createState() => _QuestHqShareSheetState();
}

class _QuestHqShareSheetState extends State<QuestHqShareSheet> {
  final GlobalKey _cardKey = GlobalKey();
  bool _sharing = false;

  String get _link => buildQuestHqLink(questText: widget.questText);

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: _link));
    HapticFeedback.lightImpact();
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Link copied')),
    );
  }

  void _shareToStory() {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop();
    context.push('/create-story');
  }

  Future<void> _shareExternal() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    HapticFeedback.mediumImpact();

    try {
      final filePaths = <String>[];
      if (!kIsWeb) {
        final boundary =
            _cardKey.currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (boundary != null) {
          final image = await boundary.toImage(pixelRatio: 3.0);
          final byteData =
              await image.toByteData(format: ui.ImageByteFormat.png);
          if (byteData != null) {
            final tempDir = await getTemporaryDirectory();
            final file = File(
              '${tempDir.path}/quest_hq_${DateTime.now().millisecondsSinceEpoch}.png',
            );
            await file.writeAsBytes(byteData.buffer.asUint8List());
            filePaths.add(file.path);
          }
        }
      }

      final shared = await AppShareBridge.shareOutbound(
        title: 'Quest Challenge',
        text: '${widget.questText}\n$_link',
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
      debugPrint('[QuestHqShareSheet] Share error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't share quest. Try again.")),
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
                        colors: [colors.questBlue, const Color(0xFF0EA5E9)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.category.toUpperCase(),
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
                            widget.questText,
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
