---
trigger: always_on
description: Enforces ultra-low-token, surgical inline code fixes and bug resolution in Flutter, integrating directly with flutter-lean guardrails to prevent full-file rewrites, scope creep, and heavy builds.
---

# Inline Code & Bug-Fix Guard (Flutter-Lean Integrated)

Whenever fixing a bug, analyzer warning, runtime exception, or broken UI/state behavior:

1. **Obey `flutter-lean` Guardrails Strictly:** Follow all `flutter-lean` / `flutter-lean-workflow` rules—targeted line-range reads only, zero full-file rewrites, zero unapproved `flutter build` / `flutter run` commands on 8GB RAM, sequential CLI checks only, and terse 1–3 sentence responses.
2. **Minimum-Token Triage:** Read **only** the exact failing stack-trace lines, target symbol definition, and immediate caller in a single batched read. Never explore unrelated directories or read generated files (`*.g.dart`, `*.freezed.dart`) unless debugging codegen.
3. **Surgical Inline Patches Only:** Apply the smallest possible block/line replacement. Never rewrite an entire `.dart` file for a localized fix, and never refactor unrelated code during a bug fix.
4. **Root-Cause Over Band-Aids:** Fix the underlying nullability, layout constraint, Riverpod disposal, or Drift stream issue—never silence errors with blind `!` operators, empty `catch (_) {}` blocks, or `// ignore:` comments unless justified.
5. **Escalate to Skill When Multi-Layered:** If a bug spans multiple layers (Riverpod + Drift + UI), involves race conditions/disposal leaks, or fails after 1 fix attempt, load `.agents/skills/flutter-surgical-bugfix/SKILL.md`.
