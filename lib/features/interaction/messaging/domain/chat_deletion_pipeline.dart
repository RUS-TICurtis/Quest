import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class PendingChatDeletionJob {
  final String chatId;
  final bool deleteForBoth;
  final bool clearHistoryOnly;
  final Timer timer;

  const PendingChatDeletionJob({
    required this.chatId,
    required this.deleteForBoth,
    required this.clearHistoryOnly,
    required this.timer,
  });
}

/// Telegram-style 5-second Undo deletion pipeline.
///
/// Stage 1: Soft-hides threads in UI (`state` holds `pendingChatIds`) with zero
/// premature SQLite/network mutations while the 5-second countdown runs.
/// Stage 2–4: On timer expiry (or [flushAllPending]), commits hard deletion
/// (remote RPC + Drift wipe + reference-counted local media GC).
class ChatDeletionPipelineNotifier extends Notifier<Set<String>> {
  final Map<String, PendingChatDeletionJob> _jobs = {};

  @override
  Set<String> build() {
    ref.onDispose(() {
      for (final job in _jobs.values) {
        job.timer.cancel();
      }
      _jobs.clear();
    });
    return const <String>{};
  }

  static const Duration undoGraceWindow = Duration(seconds: 5);

  void scheduleDeletion({
    required List<String> chatIds,
    bool deleteForBoth = false,
    bool clearHistoryOnly = false,
  }) {
    final validIds = chatIds
        .where((id) => id.isNotEmpty && id != 'ai_coach' && id != 'pocket')
        .toList();
    if (validIds.isEmpty && !clearHistoryOnly) return;

    final targets = clearHistoryOnly ? chatIds : validIds;
    final nextHidden = Set<String>.from(state);

    for (final id in targets) {
      _jobs[id]?.timer.cancel();
      if (!clearHistoryOnly) {
        nextHidden.add(id);
      }
      final timer = Timer(undoGraceWindow, () {
        _commitSingle(id);
      });
      _jobs[id] = PendingChatDeletionJob(
        chatId: id,
        deleteForBoth: deleteForBoth,
        clearHistoryOnly: clearHistoryOnly,
        timer: timer,
      );
    }
    state = nextHidden;
  }

  /// Cancels pending deletion for [chatIds] and restores them immediately in UI.
  bool undo(Iterable<String> chatIds) {
    var restoredAny = false;
    final nextHidden = Set<String>.from(state);
    for (final id in chatIds) {
      final job = _jobs.remove(id);
      if (job != null) {
        job.timer.cancel();
        restoredAny = true;
      }
      nextHidden.remove(id);
    }
    if (restoredAny || nextHidden.length != state.length) {
      state = nextHidden;
    }
    return restoredAny;
  }

  Future<void> _commitSingle(String chatId) async {
    final job = _jobs.remove(chatId);
    if (job == null) return;
    job.timer.cancel();

    final notifier = ref.read(chatProvider.notifier);
    if (job.clearHistoryOnly) {
      await notifier.clearHistory(chatId);
    } else {
      await notifier.deleteThread(
        chatId,
        deleteForBoth: job.deleteForBoth,
      );
    }

    if (state.contains(chatId)) {
      final nextHidden = Set<String>.from(state)..remove(chatId);
      state = nextHidden;
    }
  }

  /// Commits all pending deletions immediately (e.g., when app backgrounds).
  Future<void> flushAllPending() async {
    if (_jobs.isEmpty) return;
    final ids = _jobs.keys.toList();
    for (final id in ids) {
      await _commitSingle(id);
    }
  }
}

final chatDeletionPipelineProvider =
    NotifierProvider<ChatDeletionPipelineNotifier, Set<String>>(
  ChatDeletionPipelineNotifier.new,
);
