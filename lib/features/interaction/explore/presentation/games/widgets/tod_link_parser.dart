/// Parsed destination from a pasted Truth or Dare link.
class ParsedTodLink {
  final String? sessionId;
  final String? inviteId;
  final String? peerUid;
  final String? peerName;

  const ParsedTodLink({
    this.sessionId,
    this.inviteId,
    this.peerUid,
    this.peerName,
  });

  bool get hasSession => sessionId != null && sessionId!.isNotEmpty;
}

/// Parses `https://qwst.run/tod/<sessionId>`,
/// `https://questrun-one.vercel.app/tod/<sessionId>`, `quest://tod/<sessionId>`,
/// `qwst.run/tod/<sessionId>`, or `qwst.run/explore/games/truth-or-dare?session=<id>`.
ParsedTodLink? parseTruthOrDareLink(String rawInput) {
  final trimmed = rawInput.trim().replaceAll(RegExp(r'[.,;!?)>]+$'), '');
  if (trimmed.isEmpty) return null;

  final lower = trimmed.toLowerCase();
  if (lower.startsWith('quest://tod/')) {
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final sessionId = uri.pathSegments.first.trim();
      if (sessionId.isNotEmpty) {
        return ParsedTodLink(
          sessionId: sessionId,
          inviteId: uri.queryParameters['inviteId']?.trim(),
          peerUid: uri.queryParameters['peerUid']?.trim(),
          peerName: uri.queryParameters['peer']?.trim(),
        );
      }
    }
    return null;
  }

  final normalized = lower.startsWith('http://') || lower.startsWith('https://')
      ? trimmed
      : ((lower.contains('qwst.run/') ||
                lower.contains('questrun-one.vercel.app/'))
            ? 'https://$trimmed'
            : null);
  if (normalized == null) return null;

  final uri = Uri.tryParse(normalized);
  final host = uri?.host.toLowerCase() ?? '';
  final isKnownHost =
      host.endsWith('qwst.run') || host == 'questrun-one.vercel.app';
  if (uri == null || !isKnownHost) {
    return null;
  }

  final segments = uri.pathSegments.map((s) => s.toLowerCase()).toList();
  String? sessionId;

  if (segments.length >= 2 && segments[0] == 'tod') {
    sessionId = uri.pathSegments[1].trim();
  } else if (segments.contains('truth-or-dare')) {
    sessionId = uri.queryParameters['session']?.trim();
  } else {
    return null;
  }

  if (sessionId == null || sessionId.isEmpty) return null;

  return ParsedTodLink(
    sessionId: sessionId,
    inviteId: uri.queryParameters['inviteId']?.trim(),
    peerUid: uri.queryParameters['peerUid']?.trim(),
    peerName: uri.queryParameters['peer']?.trim(),
  );
}

/// Builds the canonical shareable Truth or Dare link.
String buildTruthOrDareLink({
  String? sessionId,
  String? inviteId,
  String? peerName,
}) {
  if (sessionId == null || sessionId.trim().isEmpty) {
    return 'https://qwst.run/tod';
  }
  final params = <String, String>{};
  if (inviteId != null && inviteId.trim().isNotEmpty) {
    params['inviteId'] = inviteId.trim();
  }
  if (peerName != null && peerName.trim().isNotEmpty) {
    params['peer'] = peerName.trim();
  }
  return Uri.https(
    'qwst.run',
    '/tod/${sessionId.trim()}',
    params.isEmpty ? null : params,
  ).toString();
}
