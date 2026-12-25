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
  final int initialProximityKm;
  final String initialEmoji;
  final String initialStatusText;
  final Future<void> Function({
    required RadarVisibilityMode mode,
    DateTime? ghostUntil,
    required bool isFuzzy,
    required int proximityKm,
    required String statusEmoji,
    required String statusText,
  }) onSave;

  const RadarPrivacySheet({
    super.key,
    required this.initialMode,
    this.initialGhostUntil,
    required this.initialFuzzy,
    this.initialProximityKm = 15,
    required this.initialEmoji,
    required this.initialStatusText,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    required RadarVisibilityMode initialMode,
    DateTime? initialGhostUntil,
    required bool initialFuzzy,
    int initialProximityKm = 15,
    required String initialEmoji,
    required String initialStatusText,
    required Future<void> Function({
      required RadarVisibilityMode mode,
      DateTime? ghostUntil,
      required bool isFuzzy,
      required int proximityKm,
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => RadarPrivacySheet(
        initialMode: initialMode,
        initialGhostUntil: initialGhostUntil,
        initialFuzzy: initialFuzzy,
        initialProximityKm: initialProximityKm,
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
  late int _proximityKm;
  late String _emoji;
  late final TextEditingController _statusController;

  static const _statusEmojis = ['', '☕', '🎧', '🏃', '🎮', '📚', '✨'];
  static const _proximityPresetsKm = [1, 5, 15, 50, 0];

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _ghostUntil = widget.initialGhostUntil;
    _isFuzzy = widget.initialFuzzy;
    _proximityKm = widget.initialProximityKm;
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
        padding: EdgeInsets.fromLTRB(16, 10, 16, bottomInset + 14),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Radar Privacy & Status',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      LucideIcons.x,
                      size: 19,
                      color: colors.textMuted,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 4),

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
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        activeColor: colors.questBlue,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          m.label,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          m.description,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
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
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('3 hours', style: TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      selected: _ghostUntil != null &&
                          _ghostUntil!.difference(DateTime.now()).inHours <= 4,
                      onSelected: (_) => setState(
                        () => _ghostUntil =
                            DateTime.now().add(const Duration(hours: 3)),
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('24 hours', style: TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      selected: _ghostUntil != null &&
                          _ghostUntil!.difference(DateTime.now()).inHours > 4,
                      onSelected: (_) => setState(
                        () => _ghostUntil =
                            DateTime.now().add(const Duration(hours: 24)),
                      ),
                    ),
                    ChoiceChip(
                      label: const Text(
                        'Until turned off',
                        style: TextStyle(fontSize: 12),
                      ),
                      visualDensity: VisualDensity.compact,
                      selected: _ghostUntil == null,
                      onSelected: (_) => setState(() => _ghostUntil = null),
                    ),
                  ],
                ),
              ],

              const Divider(height: 20),

              // Precision Toggle
              SwitchListTile.adaptive(
                dense: true,
                visualDensity: VisualDensity.compact,
                contentPadding: EdgeInsets.zero,
                secondary: Icon(
                  LucideIcons.radar,
                  size: 18,
                  color: colors.questBlue,
                ),
                activeTrackColor: colors.questBlue,
                value: _isFuzzy,
                title: Text(
                  'Approximate Location (~500m)',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Snaps your pin to a neighborhood grid',
                  style: TextStyle(color: colors.textMuted, fontSize: 11.5),
                ),
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _isFuzzy = v);
                },
              ),

              const SizedBox(height: 8),
              Text(
                'Discovery Proximity',
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: _proximityPresetsKm.map((km) {
                  final label = km == 0 ? 'Any' : '$km km';
                  return ChoiceChip(
                    label: Text(label, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    selected: _proximityKm == km,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() => _proximityKm = km);
                    },
                  );
                }).toList(),
              ),

              const SizedBox(height: 10),
              Text(
                'Map Status Bubble',
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: _statusEmojis.map((e) {
                  final selected = _emoji == e;
                  return GestureDetector(
                    onTap: () => setState(() => _emoji = e),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? colors.questBlue.withValues(alpha: 0.18)
                            : colors.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? colors.questBlue : colors.border,
                        ),
                      ),
                      child: Text(
                        e.isEmpty ? 'None' : e,
                        style: TextStyle(
                          fontSize: e.isEmpty ? 11.5 : 15,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _statusController,
                maxLength: 60,
                style: TextStyle(color: colors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'What are you up to? (optional)',
                  hintStyle: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  filled: true,
                  fillColor: colors.background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: colors.border),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.questBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    Navigator.pop(context);
                    await widget.onSave(
                      mode: _mode,
                      ghostUntil: _ghostUntil,
                      isFuzzy: _isFuzzy,
                      proximityKm: _proximityKm,
                      statusEmoji: _emoji,
                      statusText: _statusController.text.trim(),
                    );
                  },
                  child: const Text(
                    'Save Settings',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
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
