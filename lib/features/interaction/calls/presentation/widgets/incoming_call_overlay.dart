import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/data/call_repository.dart';

class IncomingCallOverlay extends ConsumerWidget {
  const IncomingCallOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final incomingAsync = ref.watch(incomingCallProvider);
    final activeCall = ref.watch(callControllerProvider);
    final session = incomingAsync.value;

    if (session == null || activeCall.session?.id == session.id) {
      return const SizedBox.shrink();
    }

    if (session.receivedAt == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref
            .read(callControllerProvider.notifier)
            .acknowledgeIncomingCall(session);
      });
    }

    final colors = context.colors;
    final isVideo = session.callType == CallType.video;

    return FutureBuilder<CallPeerInfo>(
      future: ref.read(callRepositoryProvider).fetchPeerInfo(session.callerId),
      builder: (context, snapshot) {
        final callerName = snapshot.data?.displayName ?? 'Explorer';
        return SafeArea(
          bottom: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: colors.questBlue.withValues(alpha: 0.35),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: colors.questBlue.withValues(alpha: 0.2),
                  child: Icon(
                    isVideo ? LucideIcons.video : LucideIcons.phoneIncoming,
                    color: colors.questBlue,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        callerName,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        isVideo ? 'Incoming video call' : 'Incoming voice call',
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Decline',
                  style: IconButton.styleFrom(
                    backgroundColor: colors.crimson.withValues(alpha: 0.16),
                  ),
                  icon: Icon(LucideIcons.phoneOff, color: colors.crimson, size: 18),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    ref
                        .read(callControllerProvider.notifier)
                        .declineIncomingCall(session.id);
                  },
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Accept',
                  style: IconButton.styleFrom(
                    backgroundColor: colors.emerald,
                  ),
                  icon: const Icon(LucideIcons.phone, color: Colors.white, size: 18),
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    await ref
                        .read(callControllerProvider.notifier)
                        .acceptIncomingCall(session);
                    if (context.mounted) {
                      context.push('/call/${session.id}');
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
