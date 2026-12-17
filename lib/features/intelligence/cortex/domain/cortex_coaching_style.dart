/// Coaching style presets for the Cortex AI Guide.
enum CortexCoachingStyle {
  direct(
    id: 'direct',
    label: 'Direct',
    description: 'Crisp, candid feedback with zero fluff.',
    promptDirective:
        'Coaching Style (Direct): Be concise, candid, and straight to the point. Prioritize clarity and immediate next steps.',
  ),
  supportive(
    id: 'supportive',
    label: 'Supportive',
    description: 'Warm encouragement paired with realistic momentum.',
    promptDirective:
        'Coaching Style (Supportive): Be warm, encouraging, and grounded. Validate effort while guiding toward one manageable step.',
  ),
  tactical(
    id: 'tactical',
    label: 'Tactical',
    description: 'Step-by-step execution plans, checklists, and timeboxes.',
    promptDirective:
        'Coaching Style (Tactical): Structure advice into concrete numbered steps, timeboxes, and measurable checkpoints.',
  ),
  socratic(
    id: 'socratic',
    label: 'Socratic',
    description: 'Sharp reflective questions that help you unlock answers.',
    promptDirective:
        'Coaching Style (Socratic): Ask 1–2 piercing, clarifying questions alongside brief observations so the user discovers the best move.',
  );

  final String id;
  final String label;
  final String description;
  final String promptDirective;

  const CortexCoachingStyle({
    required this.id,
    required this.label,
    required this.description,
    required this.promptDirective,
  });

  static CortexCoachingStyle fromId(String? id) {
    return CortexCoachingStyle.values.firstWhere(
      (style) => style.id == id,
      orElse: () => CortexCoachingStyle.direct,
    );
  }
}
