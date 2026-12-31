import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Shared Spatial Layered Depth modal presenter using a blurred backdrop and
/// subtle spring scale/fade transition for Telegram/WhatsApp-style dialogs.
Future<T?> showSatinModalDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  String barrierLabel = 'Dismiss modal',
  double blurSigma = 14,
  double maxWidth = 400,
  EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
  bool playHaptic = true,
}) {
  if (playHaptic) {
    HapticFeedback.selectionClick();
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) {
      final colors = ctx.colors;
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: padding.add(MediaQuery.viewInsetsOf(ctx)),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Material(
                  color: colors.surface.withValues(alpha: 0.94),
                  elevation: 0,
                  shape: ContinuousRectangleBorder(
                    borderRadius: BorderRadius.circular(44),
                    side: BorderSide(
                      color: colors.border.withValues(alpha: 0.8),
                      width: 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: builder(ctx),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}
