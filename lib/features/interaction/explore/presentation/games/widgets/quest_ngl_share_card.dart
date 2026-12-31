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
import 'package:quest/features/interaction/stories/data/story_draft_payload.dart';

/// Vibrant NGL-style media card for a received anonymous message + optional
/// reply, with built-in PNG export via [RepaintBoundary] and native share sheet.
class QuestNglShareCardSheet extends StatefulWidget {
  final String messageBody;
  final String? initialReply;
  final Future<void> Function(String replyText)? onReplySaved;

  const QuestNglShareCardSheet({
    super.key,
    required this.messageBody,
    this.initialReply,
    this.onReplySaved,
  });

  static Future<void> show({
    required BuildContext context,
    required String messageBody,
    String? initialReply,
    Future<void> Function(String replyText)? onReplySaved,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B1120),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => QuestNglShareCardSheet(
        messageBody: messageBody,
        initialReply: initialReply,
        onReplySaved: onReplySaved,
      ),
    );
  }

  @override
  State<QuestNglShareCardSheet> createState() => _QuestNglShareCardSheetState();
}

class _QuestNglShareCardSheetState extends State<QuestNglShareCardSheet> {
  final GlobalKey _cardKey = GlobalKey();
  late final TextEditingController _replyController;
  bool _exporting = false;
  bool _savingReply = false;

  @override
  void initState() {
    super.initState();
    _replyController = TextEditingController(text: widget.initialReply ?? '');
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _saveReply() async {
    final text = _replyController.text.trim();
    if (text.isEmpty || widget.onReplySaved == null || _savingReply) return;
    setState(() => _savingReply = true);
    try {
      await widget.onReplySaved!(text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reply sent')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingReply = false);
    }
  }

  Future<void> _exportAndShare() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    HapticFeedback.mediumImpact();

    try {
      final boundary = _cardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;

      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      if (kIsWeb) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Image export is available on mobile and desktop.'),
            ),
          );
        }
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}/quest_ngl_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File(outPath);
      await file.writeAsBytes(byteData.buffer.asUint8List());

      final shared = await AppShareBridge.shareOutbound(
        title: 'Quest NGL',
        text: 'Send me an anonymous note',
        filePaths: [file.path],
        mimeType: 'image/png',
      );

      if (!shared && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Share menu is available on mobile.'),
          ),
        );
      }
    } catch (e) {
      debugPrint('[QuestNglShareCardSheet] Share error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't share card. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _postToStory() {
    HapticFeedback.selectionClick();
    final reply = _replyController.text.trim();
    final draft = StoryDraftPayload(
      initialTitle: widget.messageBody,
      initialCaption: reply.isNotEmpty ? reply : 'Send me an anonymous note',
      initialGradientIndex: 4,
      isAnonymousQna: true,
    );
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push('/create-story', extra: draft);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final replyPreview = _replyController.text.trim();
    final hasPersonalInfoWarning =
        StoryDraftPayload.containsPotentialPersonalInfo(widget.messageBody) ||
        StoryDraftPayload.containsPotentialPersonalInfo(replyPreview);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              RepaintBoundary(
                key: _cardKey,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFEC4899), Color(0xFFFF6B35)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Quest NGL',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Send messages anonymously',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          widget.messageBody,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                          ),
                        ),
                      ),
                      if (replyPreview.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            replyPreview,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _replyController,
                onChanged: (_) => setState(() {}),
                maxLines: 2,
                minLines: 1,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Write a reply back...',
                  hintStyle: const TextStyle(color: Colors.white54),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.08),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (hasPersonalInfoWarning) ...[
                Row(
                  children: const [
                    Icon(LucideIcons.shieldAlert, size: 14, color: Colors.amber),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Check that no personal info is visible before posting.',
                        style: TextStyle(color: Colors.amber, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  if (widget.onReplySaved != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed:
                            (_replyController.text.trim().isEmpty || _savingReply)
                                ? null
                                : _saveReply,
                        icon: const Icon(LucideIcons.send, size: 16),
                        label: Text(_savingReply ? 'Sending...' : 'Reply Back'),
                      ),
                    ),
                  if (widget.onReplySaved != null) const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFEC4899),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _postToStory,
                      icon: const Icon(LucideIcons.sparkles, size: 16),
                      label: const Text('Post to Story'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _exporting ? null : _exportAndShare,
                  icon: const Icon(LucideIcons.share2, size: 16),
                  label: Text(_exporting ? 'Sharing...' : 'Share Card'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
