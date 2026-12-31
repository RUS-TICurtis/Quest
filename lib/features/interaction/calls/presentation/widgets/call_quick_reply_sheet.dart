import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// WhatsApp/Telegram-style decline-with-quick-reply bottom sheet for incoming calls.
class CallQuickReplySheet extends StatefulWidget {
  final ValueChanged<String> onSendQuickReply;

  const CallQuickReplySheet({
    super.key,
    required this.onSendQuickReply,
  });

  static const List<String> presets = [
    "I'll call you right back.",
    "Can't talk right now. What's up?",
    'In a meeting — text me?',
    'On my way!',
  ];

  static const IconData _sendIcon = LucideIcons.sendHorizontal;

  @override
  State<CallQuickReplySheet> createState() => _CallQuickReplySheetState();
}

class _CallQuickReplySheetState extends State<CallQuickReplySheet> {
  final TextEditingController _customController = TextEditingController();

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _submit(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop();
    widget.onSendQuickReply(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.textPrimary.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Decline with message',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Divider(
                height: 0.5,
                thickness: 0.5,
                color: colors.border.withValues(alpha: 0.45),
              ),
              for (int i = 0; i < CallQuickReplySheet.presets.length; i++) ...[
                InkWell(
                  onTap: () => _submit(CallQuickReplySheet.presets[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        CallQuickReplySheet.presets[i],
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ),
                Divider(
                  height: 0.5,
                  thickness: 0.5,
                  indent: 20,
                  color: colors.border.withValues(alpha: 0.45),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _customController,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _submit,
                        decoration: InputDecoration(
                          hintText: 'Write a quick reply…',
                          isDense: true,
                          filled: true,
                          fillColor: colors.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => _submit(_customController.text),
                      icon: const Icon(CallQuickReplySheet._sendIcon, size: 20),
                      tooltip: 'Send & Decline',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
