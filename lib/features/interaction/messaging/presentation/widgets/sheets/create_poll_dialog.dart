import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class CreatePollDialog extends StatefulWidget {
  final void Function(String question, String option1, String option2) onCreate;

  const CreatePollDialog({
    super.key,
    required this.onCreate,
  });

  static Future<void> show({
    required BuildContext context,
    required void Function(String question, String option1, String option2) onCreate,
  }) {
    HapticFeedback.lightImpact();
    return showDialog(
      context: context,
      builder: (ctx) => CreatePollDialog(onCreate: onCreate),
    );
  }

  @override
  State<CreatePollDialog> createState() => _CreatePollDialogState();
}

class _CreatePollDialogState extends State<CreatePollDialog> {
  final _questionCtrl = TextEditingController();
  final _opt1Ctrl = TextEditingController();
  final _opt2Ctrl = TextEditingController();

  @override
  void dispose() {
    _questionCtrl.dispose();
    _opt1Ctrl.dispose();
    _opt2Ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final primaryColor = colors.questBlue;

    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        'Create Poll',
        style: TextStyle(
          color: colors.textPrimary,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            textCapitalization: TextCapitalization.sentences,
            controller: _questionCtrl,
            style: TextStyle(color: colors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Ask a question...',
              hintStyle: TextStyle(color: colors.textMuted),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            textCapitalization: TextCapitalization.sentences,
            controller: _opt1Ctrl,
            style: TextStyle(color: colors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Option 1',
              hintStyle: TextStyle(color: colors.textMuted),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            textCapitalization: TextCapitalization.sentences,
            controller: _opt2Ctrl,
            style: TextStyle(color: colors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Option 2',
              hintStyle: TextStyle(color: colors.textMuted),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'Cancel',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryColor,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            final q = _questionCtrl.text.trim();
            final o1 = _opt1Ctrl.text.trim();
            final o2 = _opt2Ctrl.text.trim();
            if (q.isNotEmpty && o1.isNotEmpty && o2.isNotEmpty) {
              Navigator.pop(context);
              widget.onCreate(q, o1, o2);
            }
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}
