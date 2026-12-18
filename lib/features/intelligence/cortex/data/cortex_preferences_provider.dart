import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/storage/local_storage_service.dart';

enum CortexEmojiLevel {
  none('Off', 'Do not use emojis in responses.'),
  balanced('Balanced', 'Use emojis sparingly (1–2 per reply max) where helpful.'),
  expressive('Expressive', 'Use warm, expressive emojis naturally.');

  final String label;
  final String promptInstruction;
  const CortexEmojiLevel(this.label, this.promptInstruction);
}

enum CortexCoachingStyle {
  encouraging('Encouraging', 'Warm, supportive, and motivating.'),
  direct('Direct', 'Concise, action-oriented, and to the point.'),
  socratic('Socratic', 'Ask guiding questions to help the user reflect.'),
  analytical('Analytical', 'Structured, data-driven, and step-by-step.');

  final String label;
  final String promptInstruction;
  const CortexCoachingStyle(this.label, this.promptInstruction);
}

class CortexCapability {
  final String id;
  final String label;
  final bool enabled;

  const CortexCapability({
    required this.id,
    required this.label,
    this.enabled = true,
  });

  CortexCapability copyWith({bool? enabled}) => CortexCapability(
        id: id,
        label: label,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'enabled': enabled,
      };

  factory CortexCapability.fromJson(Map<String, dynamic> json) =>
      CortexCapability(
        id: json['id'] as String? ?? '',
        label: json['label'] as String? ?? '',
        enabled: json['enabled'] as bool? ?? true,
      );
}

class CortexPreferences {
  final CortexCoachingStyle coachingStyle;
  final CortexEmojiLevel emojiLevel;
  final List<CortexCapability> capabilities;

  const CortexPreferences({
    this.coachingStyle = CortexCoachingStyle.encouraging,
    this.emojiLevel = CortexEmojiLevel.balanced,
    this.capabilities = const [
      CortexCapability(id: 'quest_planning', label: 'Quest Planning'),
      CortexCapability(id: 'habit_checkin', label: 'Habit Check-ins'),
      CortexCapability(id: 'social_prompts', label: 'Social Icebreakers'),
    ],
  });

  CortexPreferences copyWith({
    CortexCoachingStyle? coachingStyle,
    CortexEmojiLevel? emojiLevel,
    List<CortexCapability>? capabilities,
  }) =>
      CortexPreferences(
        coachingStyle: coachingStyle ?? this.coachingStyle,
        emojiLevel: emojiLevel ?? this.emojiLevel,
        capabilities: capabilities ?? this.capabilities,
      );

  Map<String, dynamic> toJson() => {
        'coaching_style': coachingStyle.name,
        'emoji_level': emojiLevel.name,
        'capabilities': capabilities.map((c) => c.toJson()).toList(),
      };

  factory CortexPreferences.fromJson(Map<String, dynamic> json) {
    final styleName = json['coaching_style'] as String?;
    final emojiName = json['emoji_level'] as String?;
    final rawCaps = json['capabilities'] as List<dynamic>?;
    return CortexPreferences(
      coachingStyle: CortexCoachingStyle.values.firstWhere(
        (e) => e.name == styleName,
        orElse: () => CortexCoachingStyle.encouraging,
      ),
      emojiLevel: CortexEmojiLevel.values.firstWhere(
        (e) => e.name == emojiName,
        orElse: () => CortexEmojiLevel.balanced,
      ),
      capabilities: rawCaps != null
          ? rawCaps
              .whereType<Map<String, dynamic>>()
              .map(CortexCapability.fromJson)
              .toList()
          : const CortexPreferences().capabilities,
    );
  }
}

class CortexPreferencesNotifier extends Notifier<CortexPreferences> {
  static const _storageKey = 'quest_cortex_preferences_v1';

  @override
  CortexPreferences build() {
    try {
      final raw = ref.read(localStorageServiceProvider).getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        return CortexPreferences.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
    return const CortexPreferences();
  }

  Future<void> _persist(CortexPreferences next) async {
    state = next;
    try {
      await ref
          .read(localStorageServiceProvider)
          .setString(_storageKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }

  void setCoachingStyle(CortexCoachingStyle style) =>
      _persist(state.copyWith(coachingStyle: style));

  void setEmojiLevel(CortexEmojiLevel level) =>
      _persist(state.copyWith(emojiLevel: level));

  void toggleCapability(String id) {
    final updated = state.capabilities
        .map((c) => c.id == id ? c.copyWith(enabled: !c.enabled) : c)
        .toList();
    _persist(state.copyWith(capabilities: updated));
  }

  void addCustomCapability(String label) {
    final trimmed = label.trim();
    if (trimmed.isEmpty) return;
    final updated = [
      ...state.capabilities,
      CortexCapability(
        id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
        label: trimmed,
      ),
    ];
    _persist(state.copyWith(capabilities: updated));
  }

  void removeCapability(String id) {
    final updated = state.capabilities.where((c) => c.id != id).toList();
    _persist(state.copyWith(capabilities: updated));
  }
}

final cortexPreferencesProvider =
    NotifierProvider<CortexPreferencesNotifier, CortexPreferences>(
  CortexPreferencesNotifier.new,
);
