import 'package:flutter/material.dart';
import 'package:quest/core/widgets/quest_button.dart';

/// "Continue with Google" button using the official Google G logo.
class QuestGoogleButton extends StatelessWidget {
  const QuestGoogleButton({
    super.key,
    required this.isLoading,
    required this.onPressed,
  });

  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return QuestButton(
      label: 'Continue with Google',
      isFullWidth: true,
      variant: QuestButtonVariant.secondary,
      leading: Image.asset(
        'assets/branding/google_g_logo.png',
        width: 20,
        height: 20,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      ),
      isLoading: isLoading,
      onPressed: onPressed,
    );
  }
}
