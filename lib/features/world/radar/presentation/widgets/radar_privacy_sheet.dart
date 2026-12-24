import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';

/// Privacy & Status settings sheet for the Radar map:
/// - Ghost Mode (with optional 3h / 24h / Until turned off timer)
/// - Audience (`Guilds & Mutuals` vs `Public Nearby`)
/// - Precision (`Approximate ~500m` vs `Exact`)
/// - Quick status emoji + text bubble
class RadarPrivacySheet extends StatefulWidget {
  final RadarVisibilityMode initialMode;
  final DateTime? initialGhostUntil;
  final bool initialFuzzy;
  final String initialEmoji;
  final String initialStatusText;
  final Future<void> Function({
    required RadarVisibilityMode mode,
    DateTime? ghostUntil,
    required bool isFuzzy,
    required String statusEmoji,
    required String statusText,
  }) onSave;

  const RadarPrivacySheet({
    super.key,
    required this.initialMode,
    this.initialGhostUntil,
    required this.initialFuzzy,
    required this.initialEmoji,
    required this.initialStatusText,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    required RadarVisibilityMode initialMode,
    DateTime? initialGhostUntil,
    required bool initialFuzzy,
    required String initialEmoji,
    required String initialStatusText,
    required Future<void> Function({
      required RadarVisibilityMode mode,
      DateTime? ghostUntil,
      required bool isFuzzy,
      required String statusEmoji,
      required String statusText,
    }) onSave,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => RadarPrivacySheet(
        initialMode: initialMode,
        initialGhostUntil: initialGhostUntil,
        initialFuzzy: initialFuzzy,
        initialEmoji: initialEmoji,
        initialStatusText: initialStatusText,
        onSave: onSave,
      ),
    );
  }

  @override
  State<RadarPrivacySheet> createState() => _RadarPrivacySheetState();
}

class _RadarPrivacySheetState extends State<RadarPrivacySheet> {
  late RadarVisibilityMode _mode;
  DateTime? _ghostUntil;
  late bool _isFuzzy;
  late String _emoji;
  late final TextEditingController _statusController;

  static const _statusEmojis = ['', '☕', '🎧', '🏃', '🎮', '📚', '✨'];

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _ghostUntil = widget.initialGhostUntil;
    _isFuzzy = widget.initialFuzzy;
    _emoji = widget.initialEmoji;
    _statusController = TextEditingController(text: widget.initialStatusText);
  }

  @override
  void dispose() {
    _statusController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 12, 18, bottomInset + 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Radar Privacy & Status',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),

              // Visibility Mode
              RadioGroup<RadarVisibilityMode>(
                groupValue: _mode,
                onChanged: (val) {
                  if (val == null) return;
                  HapticFeedback.selectionClick();
                  setState(() {
                    _mode = val;
                    if (val != RadarVisibilityMode.ghost) _ghostUntil = null;
                  });
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final m in RadarVisibilityMode.values)
                      RadioListTile<RadarVisibilityMode>(
                        value: m,
                        activeColor: colors.questBlue,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          m.label,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          m.description,
                          style:
                              TextStyle(color: colors.textMuted, fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),

              // Ghost Mode Timer
              if (_mode == RadarVisibilityMode.ghost) ...[
                const SizedBox(height: 4),
                Text(
                  'Ghost Mode Duration',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('3 hours'),
                      selected: _ghostUntil != null &&
                          _ghostUntil!.difference(DateTime.now()).inHours <= 4,
                      onSelected: (_) => setState(
                        () => _ghostUntil =
                            DateTime.now().add(const Duration(hours: 3)),
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('24 hours'),
                      selected: _ghostUntil != null &&
                          _ghostUntil!.difference(DateTime.now()).inHours > 4,
                      onSelected: (_) => setState(
                        () => _ghostUntil =
                            DateTime.now().add(const Duration(hours: 24)),
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('Until turned off'),
                      selected: _ghostUntil == null,
                      onSelected: (_) => setState(() => _ghostUntil = null),
                    ),
                  ],
                ),
              ],

              const Divider(height: 24),

              // Precision Toggle
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(LucideIcons.radar, color: colors.questBlue),
                activeTrackColor: colors.questBlue,
                value: _isFuzzy,
                title: Text(
                  'Approximate Location (~500m)',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Snaps your pin to a neighborhood grid instead of exact GPS',
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _isFuzzy = v);
                },
              ),

              const SizedBox(height: 10),
              Text(
                'Map Status Bubble',
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _statusEmojis.map((e) {
                  final selected = _emoji == e;
                  return GestureDetector(
                    onTap: () => setState(() => _emoji = e),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? colors.questBlue.withValues(alpha: 0.18)
                            : colors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? colors.questBlue : colors.border,
                        ),
                      ),
                      child: Text(
                        e.isEmpty ? 'None' : e,
                        style: TextStyle(
                          fontSize: e.isEmpty ? 12 : 16,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _statusController,
                maxLength: 60,
                style: TextStyle(color: colors.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'What are you up to? (optional)',
                  hintStyle: TextStyle(color: colors.textMuted),
                  filled: true,
                  fillColor: colors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: colors.border),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.questBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    Navigator.pop(context);
                    await widget.onSave(
                      mode: _mode,
                      ghostUntil: _ghostUntil,
                      isFuzzy: _isFuzzy,
                      statusEmoji: _emoji,
                      statusText: _statusController.text.trim(),
                    );
                  },
                  child: const Text(
                    'Save Radar Settings',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
