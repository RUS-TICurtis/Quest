# Quest — Copilot Instructions

Mirrors `.agents/rules/prompt-governance.md`. Full protocol: `.agents/skills/prompt-governance/SKILL.md`.

## Prompt Governance (run before any change)
- **Redundant request** → point to the existing implementation/rule; ask whether to extend or skip.
- **Regressive request** (breaks the 650-line file ceiling, one-public-widget-per-file, Drift offline-first, Satin Glass, `clean-ux-copy`, TextField capitalization standards, or triggers heavy `flutter build`/`flutter run`) → stop, explain the conflict, propose a compliant alternative.
- **Underspecified request** → ask 2–4 targeted multiple-choice questions; do not explore the codebase broadly first.
- **Unmade architectural decision or no matching skill in `.agents/skills/`** → pause, name the gap, give a short Context Brief with options, and create `.agents/skills/<name>/SKILL.md` before implementing.
- Otherwise proceed with lean reads, scoped `dart analyze`, and update `docs/CHANGELOG.md`.

## On-Demand Role & Language Audit
Mirrors `.agents/rules/role-language-audit-trigger.md`. Full skill: `.agents/skills/role-and-language-audit/SKILL.md`.
- **Routine tasks:** Proceed normally; only add a brief, non-blocking note on obvious role permission conflicts or critical ambiguity.
- **Audit call** (`"audit"`, `"/audit"`, `"role audit"`, `"check roles and language"`, `"audit this spec/feature"`): Run `.agents/skills/role-and-language-audit/SKILL.md` with flexible strictness (`[ASSUMED]` defaults for minor gaps; concise questions only for high-impact blind spots).

## Pre-Code Architecture Selection Gate
Mirrors `.agents/rules/architecture-selection-gate.md`. Full skill: `.agents/skills/universal-stack-selector/SKILL.md`.
- **Inspect manifest first** (`pubspec.yaml`, `package.json`, `Cargo.toml`, `build.gradle`, `pyproject.toml`, `Package.swift`, etc.) or `ARCHITECTURE.md` / ADRs. If state management and local DB are already established, follow them.
- **If undecided** for a new project/module: stop before writing application code, run `.agents/skills/universal-stack-selector/SKILL.md`, ask 3–5 concise scope questions, recommend a primary pick + lightweight alternative, wait for approval, then log the choice in `ARCHITECTURE.md` (or `.agents/project-stack.md`).
