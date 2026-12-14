/// Semantic span types inspired by TDLib's `TextEntity`.
enum TextEntityType {
  plain,
  bold,
  italic,
  strikethrough,
  code,
  mention,
  url,
}

/// A parsed segment of message text with its rendering/interaction type.
class TextEntity {
  final TextEntityType type;
  final String text;
  final String? value;

  const TextEntity({
    required this.type,
    required this.text,
    this.value,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TextEntity &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          text == other.text &&
          value == other.value;

  @override
  int get hashCode => Object.hash(type, text, value);

  @override
  String toString() => 'TextEntity($type, "$text", value: $value)';
}

/// Pure-Dart tokenizer that converts raw chat text into typed [TextEntity] spans.
class TextEntityParser {
  static final RegExp _tokenRegex = RegExp(
    r'(`[^`\n]+`)'
    r'|(\*\*[^*\n]+?\*\*)'
    r'|(~~[^~\n]+?~~)'
    r'|((?<![A-Za-z0-9_])_[^_\n]+?_(?![A-Za-z0-9_]))'
    r'|(https?:\/\/[^\s<>()]+)'
    r'|((?<![A-Za-z0-9_])@[A-Za-z0-9_]{2,32})',
  );

  static final RegExp _trailingUrlPunct = RegExp(r'[.,!?;:\)\]]+$');

  /// Parses [input] into an ordered list of non-overlapping [TextEntity] spans.
  static List<TextEntity> parse(String input) {
    if (input.isEmpty) return const [];

    final entities = <TextEntity>[];
    var cursor = 0;

    for (final match in _tokenRegex.allMatches(input)) {
      if (match.start > cursor) {
        entities.add(
          TextEntity(
            type: TextEntityType.plain,
            text: input.substring(cursor, match.start),
          ),
        );
      }

      final raw = match.group(0)!;
      if (match.group(1) != null && raw.length >= 2) {
        entities.add(
          TextEntity(
            type: TextEntityType.code,
            text: raw.substring(1, raw.length - 1),
          ),
        );
      } else if (match.group(2) != null && raw.length >= 4) {
        entities.add(
          TextEntity(
            type: TextEntityType.bold,
            text: raw.substring(2, raw.length - 2),
          ),
        );
      } else if (match.group(3) != null && raw.length >= 4) {
        entities.add(
          TextEntity(
            type: TextEntityType.strikethrough,
            text: raw.substring(2, raw.length - 2),
          ),
        );
      } else if (match.group(4) != null && raw.length >= 2) {
        entities.add(
          TextEntity(
            type: TextEntityType.italic,
            text: raw.substring(1, raw.length - 1),
          ),
        );
      } else if (match.group(5) != null) {
        final cleaned = raw.replaceFirst(_trailingUrlPunct, '');
        final trailing = raw.substring(cleaned.length);
        entities.add(
          TextEntity(
            type: TextEntityType.url,
            text: cleaned,
            value: cleaned,
          ),
        );
        if (trailing.isNotEmpty) {
          entities.add(TextEntity(type: TextEntityType.plain, text: trailing));
        }
      } else if (match.group(6) != null) {
        entities.add(
          TextEntity(
            type: TextEntityType.mention,
            text: raw,
            value: raw.substring(1),
          ),
        );
      } else {
        entities.add(TextEntity(type: TextEntityType.plain, text: raw));
      }

      cursor = match.end;
    }

    if (cursor < input.length) {
      entities.add(
        TextEntity(
          type: TextEntityType.plain,
          text: input.substring(cursor),
        ),
      );
    }

    return entities;
  }
}
