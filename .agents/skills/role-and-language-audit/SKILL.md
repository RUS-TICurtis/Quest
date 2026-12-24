---
name: role-and-language-audit
description: Audits features, prompts, and codebase specs across all system, team, and QA/tester roles, providing flexible gap remediation and toggleable Jargon-Free Executive and Technical language outputs.
---

# Comprehensive Role, Executive & Technical Language Audit

## Overview
When invoked via an audit call, evaluate the target prompt, feature spec, or codebase module across **all relevant roles** and produce structured **Executive** and/or **Technical** translations.

## Dependencies
- `prompt-governance` — Pre-flight checks for redundant, regressive, or underspecified instructions and missing-skill gates.
- `modular-components` — Enforces the 650-line ceiling (450-line soft warning) and one public widget per file.
- `clean-ux-copy` — Governs plain, jargon-free UI microcopy.
- `flutter-lean-verification` — Enforces scoped `dart analyze` and `flutter test --no-pub` targets (8GB RAM-safe).

## Quick Start
Trigger with `/audit` or `"audit [feature/prompt]"`, optionally choosing `"executive version"` (`"plain language"`) or `"technical version"` (`"dev spec"`).

## Workflow

### 1. Universal Role Audit Matrix (All Roles + QA/Testers)
Inspect the target scope through every applicable lens below. Skip roles genuinely irrelevant to the feature, and flag missing permissions, edge cases, or unmade decisions:

| Role Category | Specific Roles Audited | What the Agent Checks |
| :--- | :--- | :--- |
| **App User & Access Roles** | Guest / Unauthenticated, Standard User, Creator / Sender, Moderator, Admin / Owner | Role-based access control (RBAC), UI visibility gates, unauthorized action prevention, and multi-account/logout state cleanup. |
| **Engineering & Delivery Roles** | Product Owner / Executive, System Architect, UI/UX Designer, Frontend (Flutter) Dev, Backend / API Dev | Clear acceptance criteria, Riverpod/Drift state ownership, Satin Glass UI adherence, API contract alignment, and `<= 650`-line modularity. |
| **QA & Tester Roles** | Manual QA Tester, Automated Unit/Widget Tester, Edge-Case / Chaos Tester | Testable acceptance scenarios, offline/airplane-mode behavior, slow/flaky network states, empty/error states, and 8GB RAM / low-end device performance. |

### 2. Flexible Strictness & Gap Remediation
Operate with **adaptive, non-blocking strictness**:
- **Minor Ambiguities / Sloppy Phrasing:** Do not stall. Clean up vague instructions automatically, list any inferred decisions under an **`[Assumed Defaults]`** block, and let the user override them if needed.
- **High-Impact / Regressive Conflicts:** If an instruction breaks security/RBAC rules, Drift offline integrity, or hardware constraints, flag it clearly with **`[Conflict Warning]`**, propose the compliant fix, and ask **1–3 concise multiple-choice questions**.
- **Missing Skill / Executive Decision:** If an uncovered domain lacks a `SKILL.md` or executive decision, summarize the missing context in 3 bullets so the user can approve or request a new skill.

### 3. Dual-Language Output Modes (Requestable)
Check which language version the user requested (if unspecified, provide a **concise Executive Summary first**, followed by the **Technical Spec**, and note that either can be requested standalone):

- **Mode A: Jargon-Free Executive Version (`"executive version"` / `"plain language"`):**
  - **Zero Technical Jargon:** Ban framework/code terms (`Riverpod`, `Drift`, `isolates`, `WebSockets`, `schemas`, `widgets`, `providers`).
  - **Outcome & Risk Focused:** Describe what each user/tester role can see and do, business value, user experience flow, edge-case risks, and clear Go/No-Go decisions in plain everyday English.
- **Mode B: Technical Version (`"technical version"` / `"dev spec"`):**
  - **Exact Architectural Precision:** Map requirements directly to Flutter widgets, Riverpod providers/notifiers, Drift tables/DAOs, stream lifecycles, error handling, and scoped `dart analyze` / `flutter test --no-pub` verification targets.
  - **QA & Tester Verification Specs:** Include concrete test cases (unit, DAO, widget, and offline/lifecycle scenarios) ready for testers or automated test files.

### 4. Standard Audit Output Template
Structure every audit response cleanly using this format:

1. **Audit Verdict & Risk Level:** `Clean` / `Minor Gaps (Auto-Resolved)` / `Needs Executive Input`
2. **Role-by-Role Findings (Users, Builders & Testers):** Bullet list of gaps, permissions, and QA test scenarios per role.
3. **Requested Language Output:**
   - *Jargon-Free Executive Summary* (and/or)
   - *Technical Implementation & QA Specification*
4. **Assumed Defaults & Optional Overrides:** Short list of flexible assumptions made so you can tweak any item in one reply.

## Common Mistakes
- **Blocking routine coding tasks:** Only run the full matrix when explicitly invoked via an audit call.
- **Leaking technical jargon into Executive Mode:** Never mention framework, database, or state-library terms in Mode A.
- **Skipping QA/Tester roles:** Always include manual, automated, and offline/edge-case test perspectives.
