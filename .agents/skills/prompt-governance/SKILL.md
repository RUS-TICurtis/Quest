---
name: prompt-governance
description: Pre-flight audit for every request (redundant / regressive / underspecified instructions) plus the protocol for creating a missing skill or rule when a domain has none. Use before starting any task and whenever a request needs an unmade architectural decision.
---

# Prompt Governance & Skill-Creation Protocol

## 1. Pre-Flight Checklist (run before any tool call)
1. **Scan** `.agents/rules/` and `.agents/skills/` for anything already covering the request.
2. **Classify** the request:
   - *Redundant* → cite the existing rule/implementation; ask extend vs skip.
   - *Regressive* → state the conflicting rule, propose a compliant alternative.
   - *Underspecified* → ask 2–4 multiple-choice questions (target screen, scope, acceptance behavior, UI variation). Never start broad exploration to "figure it out".
   - *Clear* → fast path.
3. Keep clarifying questions one decision at a time, each with a recommended answer.

## 2. Missing Skill / Rule Protocol
When no skill covers the domain, or a decision is unmade:
1. **Stop** before writing feature code.
2. **Report** the gap in one line.
3. **Context Brief** (max ~10 lines): missing decisions, impact on Riverpod / Drift / 8GB RAM / Satin Glass, and 2–3 concrete options with a recommendation.
4. After the user decides, **author the skill first**:
   - Create `.agents/skills/<kebab-name>/SKILL.md` with frontmatter (`name`, `description` stating *when to use it*), then short numbered rules, a checklist, and verification commands.
   - If it must always apply, add a thin pointer rule in `.agents/rules/<kebab-name>.md` (`trigger: always_on`) that links to the skill.
   - Log it in `docs/CHANGELOG.md` per `document-changes`.
5. Only then implement the feature following the new skill.

## 3. Skill Quality Bar
- One domain per skill; under ~60 lines; imperative, testable rules (no vague advice).
- Reference real project paths and tokens (`lib/core/theme/app_colors_extension.dart`, `context.colors`).
- Never duplicate an existing skill — extend it instead.
