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

## Inline Code & Bug-Fix Guard (Flutter-Lean Integrated)
Mirrors `.agents/rules/inline-bugfix-guard.md`. Full skill: `.agents/skills/flutter-surgical-bugfix/SKILL.md`.
- Obey `flutter-lean`: targeted line-range reads only, zero full-file rewrites, zero unapproved `flutter build`/`flutter run` on 8GB RAM, sequential CLI checks only, terse 1–3 sentence replies.
- Read only failing stack-trace lines, target symbol, and immediate caller; apply the smallest root-cause patch (no blind `!`, empty `catch (_) {}`, or unjustified `// ignore:`).
- Escalate multi-layer, lifecycle/race-condition, or failed-after-1-attempt bugs to `.agents/skills/flutter-surgical-bugfix/SKILL.md` (with a 2-strike token cap).

## Coding Agent Prompt Queue & Sequence Guard (IDE + CLI)
Mirrors `.agents/rules/agent-prompt-queue-guard.md`. Full skill: `.agents/skills/agent-task-sequencer/SKILL.md`.
- Maintain `.agents/queue.json` as the single shared queue across Antigravity IDE, Antigravity 2.0, VS Code, and CLI agents.
- Checkpoint atomically (`in_progress` before edits, `completed` with summary + files after scoped verification passes) so rate limits, quota resets, and account switches resume cleanly.
- Respect `scheduledAfter` timestamps; use `.agents/scripts/wake_ide_queue.ps1` for closed-IDE scheduled wake-up or headless CLI execution.

## Lean Dependency & Zero-Bloat Package Guard
Mirrors `.agents/rules/lean-dependency-guard.md`. Full skill: `.agents/skills/lean-dependency-auditor/SKILL.md`.
- Native SDK / stdlib first, existing dependencies second; never install a package for anything solvable in `< 120` lines of modular Dart.
- Avoid heavy native binaries, bundled fonts/assets, or extra `build_runner` overhead on 8GB RAM unless justified.
- Never run `flutter pub add` or edit `pubspec.yaml` silently—run `.agents/skills/lean-dependency-auditor/SKILL.md` and ask for approval first.
