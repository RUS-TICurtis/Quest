import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Modal dialog for updating the user's Supabase password.
class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const ChangePasswordDialog(),
    );
  }

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    final colors = context.colors;
    final newPass = _newPassCtrl.text.trim();
    final confirmPass = _confirmPassCtrl.text.trim();

    if (newPass.length < 6) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Password must be at least 6 characters'),
          backgroundColor: colors.crimson,
        ),
      );
      return;
    }
    if (newPass != confirmPass) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Passwords do not match'),
          backgroundColor: colors.crimson,
        ),
      );
      return;
    }

    Navigator.pop(context);
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: newPass),
      );
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Password updated successfully!'),
          backgroundColor: colors.emerald,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not update password: $e'),
          backgroundColor: colors.crimson,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      backgroundColor: colors.surface,
      title: Text(
        'Change Password',
        style: TextStyle(
          color: colors.textPrimary,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            enableSuggestions: false,
            controller: _newPassCtrl,
            obscureText: _obscureNew,
            style: TextStyle(color: colors.textPrimary),
            decoration: InputDecoration(
              labelText: 'New Password',
              prefixIcon: const Icon(LucideIcons.lock),
              suffixIcon: IconButton(
                tooltip: 'Toggle password visibility',
                icon: Icon(_obscureNew ? LucideIcons.eyeOff : LucideIcons.eye),
                onPressed: () => setState(() => _obscureNew = !_obscureNew),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            enableSuggestions: false,
            controller: _confirmPassCtrl,
            obscureText: _obscureConfirm,
            style: TextStyle(color: colors.textPrimary),
            decoration: InputDecoration(
              labelText: 'Confirm New Password',
              prefixIcon: const Icon(LucideIcons.lock),
              suffixIcon: IconButton(
                tooltip: 'Toggle password visibility',
                icon: Icon(
                  _obscureConfirm ? LucideIcons.eyeOff : LucideIcons.eye,
                ),
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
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
          style: ElevatedButton.styleFrom(backgroundColor: colors.questBlue),
          onPressed: _submit,
          child: const Text(
            'Update',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
