import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class AddContactDialog extends StatefulWidget {
  const AddContactDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (_) => const AddContactDialog(),
    );
  }

  @override
  State<AddContactDialog> createState() => _AddContactDialogState();
}

class _AddContactDialogState extends State<AddContactDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final raw = _controller.text.trim();
    if (raw.isEmpty) return;

    setState(() => _isSubmitting = true);
    try {
      final isUuid = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(raw);

      String? resolvedUserId;
      String? resolvedName;

      if (isUuid) {
        resolvedUserId = raw;
      } else {
        final handle = raw.startsWith('@') ? raw.substring(1) : raw;
        final profile = await Supabase.instance.client
            .from('profiles')
            .select('id, name, username')
            .eq('username', handle)
            .maybeSingle();

        if (profile != null) {
          resolvedUserId = profile['id'] as String?;
          resolvedName = (profile['name'] as String?) ?? (profile['username'] as String?);
        }
      }

      if (!mounted) return;

      if (resolvedUserId == null || resolvedUserId.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Quest user not found. Enter a valid @username or user id.')),
        );
        return;
      }

      Navigator.pop(context);
      HapticFeedback.lightImpact();

      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      if (currentUserId != null && resolvedUserId == currentUserId) {
        context.push('/connect/pocket');
        return;
      }

      final encodedName = Uri.encodeComponent(resolvedName ?? raw);
      context.push('/connect/dm/$resolvedUserId?name=$encodedName');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to start chat right now. Please try again.')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        'Start Conversation',
        style: TextStyle(
          color: colors.textPrimary,
          fontWeight: FontWeight.bold,
          fontSize: 17,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Enter a Quest @handle or ID to start a conversation:',
            style: TextStyle(color: colors.textMuted, fontSize: 13.5),
          ),
          const SizedBox(height: 14),
          TextField(
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            enableSuggestions: false,
            controller: _controller,
            style: TextStyle(color: colors.textPrimary, fontSize: 14.5),
            cursorColor: colors.questBlue,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: 'e.g. @handle or Quest ID',
              hintStyle: TextStyle(color: colors.textMuted, fontSize: 13.5),
              filled: true,
              fillColor: colors.background,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.questBlue, width: 1.5),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.questBlue,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            elevation: 0,
          ),
          onPressed: _isSubmitting ? null : _submit,
          child: Text(_isSubmitting ? 'Checking...' : 'Message'),
        ),
      ],
    );
  }
}
