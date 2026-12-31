/// Extracts a Quest NGL handle from a pasted URL (`https://qwst.run/ngl/alice`,
/// `https://questrun-one.vercel.app/ngl/alice`, `quest://ngl/alice`,
/// `qwst.run/ngl/alice`), or `@handle`.
String? parseQuestNglHandle(String rawInput) {
  final trimmed = rawInput.trim().replaceAll(RegExp(r'[.,;!?)>]+$'), '');
  if (trimmed.isEmpty) return null;

  // Match quest://ngl/<handle> custom scheme.
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('quest://ngl/')) {
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      return _sanitizeHandle(uri.pathSegments.first);
    }
  }

  // Match full or scheme-less qwst.run/ngl/<handle> or questrun-one.vercel.app/ngl/<handle>.
  final normalizedUrl = lower.startsWith('http://') || lower.startsWith('https://')
      ? trimmed
      : ((lower.contains('qwst.run/ngl/') ||
                lower.contains('questrun-one.vercel.app/ngl/'))
            ? 'https://$trimmed'
            : null);

  if (normalizedUrl != null) {
    final uri = Uri.tryParse(normalizedUrl);
    final host = uri?.host.toLowerCase() ?? '';
    final isKnownHost =
        host.endsWith('qwst.run') || host == 'questrun-one.vercel.app';
    if (uri != null &&
        isKnownHost &&
        uri.pathSegments.length >= 2 &&
        uri.pathSegments[0].toLowerCase() == 'ngl') {
      final candidate = uri.pathSegments[1].trim();
      return _sanitizeHandle(candidate);
    }
  }

  // Fallback: @handle
  if (trimmed.startsWith('@') && trimmed.length > 1) {
    return _sanitizeHandle(trimmed.substring(1));
  }

  return null;
}

/// Builds the canonical shareable Quest NGL link for a user handle.
String buildQuestNglLink(String handle) =>
    'https://qwst.run/ngl/${handle.trim().replaceFirst(RegExp(r'^@+'), '')}';

String? _sanitizeHandle(String raw) {
  final cleaned = raw.trim().replaceFirst(RegExp(r'^@+'), '');
  if (cleaned.isEmpty || cleaned.contains(RegExp(r'\s'))) return null;
  return cleaned;
}
