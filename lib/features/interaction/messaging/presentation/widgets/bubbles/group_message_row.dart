import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Wraps an incoming group chat bubble with a `32dp` circular sender avatar
/// pinned to the bottom-left of consecutive message stacks (`showAvatar == true`).
/// Earlier bubbles in the same stack reserve the horizontal slot so edges align.
class GroupMessageRow extends StatelessWidget {
  final Widget child;
  final String senderName;
  final String? avatarUrl;
  final bool showAvatar;
  final VoidCallback? onAvatarTap;

  const GroupMessageRow({
    super.key,
    required this.child,
    required this.senderName,
    this.avatarUrl,
    required this.showAvatar,
    this.onAvatarTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        SizedBox(
          width: 36,
          child: showAvatar
              ? Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: GestureDetector(
                    onTap: onAvatarTap == null
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            onAvatarTap!();
                          },
                    child: AppAvatar(
                      name: senderName,
                      avatarUrl: avatarUrl,
                      radius: 15,
                      fontSize: 12,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(child: child),
      ],
    );
  }
}
