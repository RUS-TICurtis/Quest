# Quest — Copilot Instructions

Mirrors `.agents/rules/prompt-governance.md`. Full protocol: `.agents/skills/prompt-governance/SKILL.md`.

## Prompt Governance (run before any change)
- **Redundant request** → point to the existing implementation/rule; ask whether to extend or skip.
- **Regressive request** (breaks the 650-line file ceiling, one-public-widget-per-file, Drift offline-first, Satin Glass, `clean-ux-copy`, TextField capitalization standards, or triggers heavy `flutter build`/`flutter run`) → stop, explain the conflict, propose a compliant alternative.
- **Underspecified request** → ask 2–4 targeted multiple-choice questions; do not explore the codebase broadly first.
- **Unmade architectural decision or no matching skill in `.agents/skills/`** → pause, name the gap, give a short Context Brief with options, and create `.agents/skills/<name>/SKILL.md` before implementing.
- Otherwise proceed with lean reads, scoped `dart analyze`, and update `docs/CHANGELOG.md`.
