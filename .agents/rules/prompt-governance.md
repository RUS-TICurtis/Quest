---
trigger: always_on
description: Audits user instructions for ambiguity, regression, or missing architectural decisions before executing tools, and prompts the user with exact context to fetch or create missing skills/rules.
---

# Prompt Governance & Executive Decision Gate

**CRITICAL INSTRUCTION FOR ALL AGENTS:** Before reading files, running commands, or writing code on **any** user request, run this pre-flight check. Full protocol: `.agents/skills/prompt-governance/SKILL.md`.

## 1. Instruction Quality & Regression Audit
- **Redundant**: The request is already implemented or already enforced by an active rule/skill → name the existing implementation/rule in one sentence and ask whether to extend or skip.
- **Regressive**: The request conflicts with established architecture (650-line file ceiling, one public widget per file, Drift offline-first sync, no unapproved `flutter build`/`flutter run` on the 8GB RAM machine, Satin Glass baseline, `clean-ux-copy`, `textfield-standards`) → stop, state the conflict, and propose a compliant alternative before proceeding.
- **Underspecified**: The request is vague (e.g. "fix the chat", "make it prettier", "add notifications") with no target screen, scope, or acceptance behavior → do **not** guess or explore broadly. Ask **2–4 targeted multiple-choice questions** first.

## 2. Executive Decision & Missing Skill/Rule Gate
If the request needs an **unmade architectural decision** (state pattern, caching strategy, gesture behavior, UI variation) **or** touches a domain with no `SKILL.md` in `.agents/skills/`:
1. **Pause** — do not write feature code yet.
2. **Name the gap** — e.g. "No skill exists for media caching / audio playback / routing."
3. **Output a Context Brief**: the missing decisions, how they affect Riverpod / Drift / 8GB RAM / Satin Glass constraints, and a ready-to-paste prompt to fetch an existing skill or have the agent author a new `.agents/skills/<name>/SKILL.md` first.

## 3. Fast Path
Proceed straight to lean reads and implementation only when the request is specific about target files/features, non-regressive against every active rule, and fully covered by existing skills.
