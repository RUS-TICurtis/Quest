import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/interaction/calls/data/call_log_repository.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_history_tile.dart';

/// Dedicated Calls history view backed by reactive Drift [CallLogs] stream with
/// All / Missed filters, anti-card edge-to-edge list rows, and 1-tap callbacks.
class CallHistoryScreen extends ConsumerStatefulWidget {
  const CallHistoryScreen({super.key});

  static const IconData _phoneIcon = LucideIcons.phone;

  @override
  ConsumerState<CallHistoryScreen> createState() => _CallHistoryScreenState();
}

class _CallHistoryScreenState extends ConsumerState<CallHistoryScreen> {
  bool _missedOnly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final repo = ref.read(callLogRepositoryProvider);
      unawaited(repo.markMissedCallsRead());
      final uid = ref.read(authProvider).user?.id;
      if (uid != null && uid.isNotEmpty) {
        unawaited(repo.syncFromRemote(uid));
      }
    });
  }

  Future<void> _placeCall(CallLog log, CallType type) async {
    try {
      final session = await ref.read(callControllerProvider.notifier).startCall(
            calleeId: log.peerId,
            callType: type,
            roomId: log.roomId,
          );
      if (mounted) {
        context.push('/call/${session.id}');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final logsAsync = ref.watch(callLogsStreamProvider(_missedOnly));

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        title: Text(
          'Calls',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: [
                    _FilterPill(
                      label: 'All',
                      selected: !_missedOnly,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _missedOnly = false);
                      },
                    ),
                    const SizedBox(width: 8),
                    _FilterPill(
                      label: 'Missed',
                      selected: _missedOnly,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _missedOnly = true);
                      },
                    ),
                  ],
                ),
              ),
              Divider(
                height: 0.5,
                thickness: 0.5,
                color: colors.border.withValues(alpha: 0.45),
              ),
            ],
          ),
        ),
      ),
      body: logsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text(
            'Could not load calls',
            style: TextStyle(color: colors.textSecondary),
          ),
        ),
        data: (logs) {
          if (logs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CallHistoryScreen._phoneIcon,
                      size: 40,
                      color: colors.textSecondary.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _missedOnly ? 'No missed calls' : 'No recent calls',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Start a voice or video call from any direct message.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            itemCount: logs.length,
            separatorBuilder: (_, _) => Divider(
              height: 0.5,
              thickness: 0.5,
              indent: 76,
              color: colors.border.withValues(alpha: 0.45),
            ),
            itemBuilder: (context, index) {
              final log = logs[index];
              return CallHistoryTile(
                log: log,
                onVoiceCall: () => unawaited(_placeCall(log, CallType.audio)),
                onVideoCall: () => unawaited(_placeCall(log, CallType.video)),
                onDelete: () => unawaited(
                  ref.read(callLogRepositoryProvider).deleteCallLog(log.callId),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? colors.textPrimary
              : colors.textPrimary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? colors.background : colors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
