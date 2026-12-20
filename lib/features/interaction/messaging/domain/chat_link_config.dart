/// Centralized link prefixes and handle validation rules for Quest containers
/// and user profiles. Updating the constants here changes all formatted links
/// across creation wizards, invite cards, and room info screens.
class ChatLinkConfig {
  const ChatLinkConfig._();

  /// Public link prefix for groups, forums, and channels.
  /// Susceptible to future domain updates.
  static const String containerDomainPrefix = 'q.runners/';

  /// Public link prefix for individual user profiles.
  /// Susceptible to future domain updates.
  static const String profileDomainPrefix = 'q.runner/';

  /// Allowed handle format: 5 to 32 letters, digits, or underscores.
  static final RegExp handleRegex = RegExp(r'^[a-zA-Z0-9_]{5,32}$');

  /// Normalizes user-entered handle text (strips leading `@`, trims, lowercases).
  static String normalizeHandle(String raw) {
    var cleaned = raw.trim().toLowerCase();
    if (cleaned.startsWith('@')) {
      cleaned = cleaned.substring(1);
    }
    return cleaned;
  }

  /// Returns true if [raw] matches the 5–32 char alphanumeric/underscore rule.
  static bool isValidHandle(String raw) {
    return handleRegex.hasMatch(normalizeHandle(raw));
  }

  /// Formats a public group/forum/channel URL using [containerDomainPrefix].
  static String containerLink(String handle) {
    return '$containerDomainPrefix${normalizeHandle(handle)}';
  }

  /// Formats a private invite link using [containerDomainPrefix].
  static String inviteLink(String inviteCode) {
    final normalized =
        inviteCode.startsWith('+') ? inviteCode : '+$inviteCode';
    return '$containerDomainPrefix$normalized';
  }

  /// Formats an individual user profile URL using [profileDomainPrefix].
  static String profileLink(String handle) {
    return '$profileDomainPrefix${normalizeHandle(handle)}';
  }

  /// Converts a free-text group or channel name into a valid base handle slug
  /// (lowercase letters, digits, underscores; max 32 chars).
  /// Returns an empty string if no valid characters exist yet.
  static String slugifyHandle(String title) {
    var slug = title
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (slug.length > 32) {
      slug = slug.substring(0, 32).replaceAll(RegExp(r'_+$'), '');
    }
    return slug;
  }

  /// Generates up to 4 valid handle suggestions (5–32 chars) from [title].
  static List<String> suggestHandles(String title) {
    final base = slugifyHandle(title);
    if (base.isEmpty) return const [];

    final year = DateTime.now().year.toString();
    final rawCandidates = <String>[
      base.length >= 5 ? base : '${base}_club',
      '${_trimForSuffix(base, 3)}_hq',
      '${_trimForSuffix(base, 5)}_team',
      '${_trimForSuffix(base, year.length + 1)}_$year',
    ];

    final seen = <String>{};
    final results = <String>[];
    for (final candidate in rawCandidates) {
      if (isValidHandle(candidate) && seen.add(candidate)) {
        results.add(candidate);
      }
    }
    return results;
  }

  static String _trimForSuffix(String base, int suffixLen) {
    final maxBase = 32 - suffixLen;
    if (base.length <= maxBase) return base;
    return base.substring(0, maxBase).replaceAll(RegExp(r'_+$'), '');
  }
}
