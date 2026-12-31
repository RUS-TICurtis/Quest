/// Zero-identity pre-fill payload for `StoryCreatorScreen`.
///
/// Intentionally excludes sender IDs, note IDs, and timestamps so anonymous
/// Q&A responses posted to Stories can never leak or correlate sender identity.
class StoryDraftPayload {
  final String initialTitle;
  final String initialCaption;
  final int initialGradientIndex;
  final bool isAnonymousQna;

  const StoryDraftPayload({
    required this.initialTitle,
    required this.initialCaption,
    this.initialGradientIndex = 0,
    this.isAnonymousQna = false,
  });

  /// Lightweight client-side check for accidental personal info (`@handles`,
  /// email addresses, or phone-like digit sequences) inside anonymous text.
  static bool containsPotentialPersonalInfo(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final hasEmail = RegExp(r'\b[\w.+-]+@[\w-]+\.[\w.-]+\b').hasMatch(trimmed);
    final hasHandle = RegExp(r'(^|\s)@[a-zA-Z0-9_]{2,}').hasMatch(trimmed);
    final hasPhone = RegExp(r'(\+?\d[\d\s\-()]{7,}\d)').hasMatch(trimmed);
    return hasEmail || hasHandle || hasPhone;
  }
}
