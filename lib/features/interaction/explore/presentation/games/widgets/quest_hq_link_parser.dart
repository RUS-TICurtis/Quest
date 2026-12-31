/// Parsed parameters from a pasted or deep-linked Quest HQ URL.
class ParsedQuestHqLink {
  final String? questText;
  final String? recipientHandle;
  final String? threadId;
  final String? tab;

  const ParsedQuestHqLink({
    this.questText,
    this.recipientHandle,
    this.threadId,
    this.tab,
  });

  bool get hasAnyTarget =>
      (questText != null && questText!.isNotEmpty) ||
      (recipientHandle != null && recipientHandle!.isNotEmpty) ||
      (threadId != null && threadId!.isNotEmpty);
}

/// Parses `https://qwst.run/quests?q=...&to=...` or `qwst.run/quest-hq?...`.
ParsedQuestHqLink? parseQuestHqLink(String rawInput) {
  final trimmed = rawInput.trim();
  if (trimmed.isEmpty) return null;

  final normalized =
      trimmed.startsWith('http://') || trimmed.startsWith('https://')
          ? trimmed
          : (trimmed.toLowerCase().contains('qwst.run/')
              ? 'https://$trimmed'
              : null);
  if (normalized == null) return null;

  final uri = Uri.tryParse(normalized);
  if (uri == null || !uri.host.toLowerCase().endsWith('qwst.run')) {
    return null;
  }

  final segments = uri.pathSegments.map((s) => s.toLowerCase()).toList();
  final isQuestRoute = segments.contains('quests') ||
      segments.contains('quest-hq') ||
      segments.contains('quests-hq');
  if (!isQuestRoute) return null;

  final quest = uri.queryParameters['q']?.trim();
  final to = uri.queryParameters['to']?.trim().replaceFirst(RegExp(r'^@+'), '');
  final threadId = uri.queryParameters['threadId']?.trim();
  final tab = uri.queryParameters['tab']?.trim();

  final parsed = ParsedQuestHqLink(
    questText: (quest != null && quest.isNotEmpty) ? quest : null,
    recipientHandle: (to != null && to.isNotEmpty) ? to : null,
    threadId: (threadId != null && threadId.isNotEmpty) ? threadId : null,
    tab: (tab != null && tab.isNotEmpty) ? tab : null,
  );
  return parsed.hasAnyTarget ? parsed : null;
}

/// Builds a canonical shareable Quest HQ link.
String buildQuestHqLink({
  String? questText,
  String? recipientHandle,
}) {
  final params = <String, String>{};
  if (questText != null && questText.trim().isNotEmpty) {
    params['q'] = questText.trim();
  }
  if (recipientHandle != null && recipientHandle.trim().isNotEmpty) {
    params['to'] = recipientHandle.trim().replaceFirst(RegExp(r'^@+'), '');
  }
  return Uri.https(
    'qwst.run',
    '/quests',
    params.isEmpty ? null : params,
  ).toString();
}

/// Deterministic FNV-1a 32-bit hex digest so completion keys remain stable
/// across Dart VM restarts and release builds (unlike `String.hashCode`).
String stableQuestKey(String threadId, String questText) {
  var hash = 0x811c9dc5;
  final input = '$threadId|$questText';
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return 'friend_quest_done_${threadId}_${hash.toRadixString(16)}';
}
