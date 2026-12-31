---
name: post-change-audit-fix
description: Structured post-change audit and closed-loop audit-fix runbook that verifies end-to-end wiring, static analysis across all touched files, test coverage, bloat/side-effect hygiene, and documentation sync until Clean.
---

# Post-Change Audit & Closed-Loop Audit-Fix

## When to Use
- The user says `"audit these changes"`, `"audit again and fix"`, `"audit-fix"`, or `"audit all scripts/pipelines"`.
- After any multi-file refactor, navigation change, permission/lifecycle update, or build-script edit.

## 4-Phase Audit-Fix Loop

### Phase 1: Diff & End-to-End Wiring Check
1. Run `git status -s` and `git diff --stat` to list **every** touched, added, and deleted file.
2. Trace every new boundary end-to-end:
   - Routes & query params: caller → router → destination screen.
   - Providers & streams: creation → consumption → lifecycle pause/resume → `dispose()`.
   - Scripts & configs: flags/hashes → actual build/runtime behavior.

### Phase 2: Hygiene, Bloat & Dead-Reference Check
1. Grep for deleted/renamed symbols across `lib/`, `test/`, and `docs/` to catch dangling references or stale doc comments.
2. Check for hidden bloat or regressions (e.g., disabled icon tree-shaking, unused packages, duplicate build artifacts, missing platform permission gates).

### Phase 3: Full-Scope Verification (8GB RAM-Safe)
1. Run scoped static analysis / syntax validation across **all** modified files (not just the subset imported by one test file).
2. Run targeted unit/widget tests covering the new or changed behavior (including narrow-screen/font-scale overflow or error/offline states where applicable).

### Phase 4: Report or Closed-Loop Fix
- **Audit-Only Mode:** Output a concise severity-ranked table (`High` / `Medium` / `Low`) with exact `file:line` links and ask whether to fix.
- **Audit-Fix Mode:** Fix all found gaps in one batched pass, update `docs/CHANGELOG.md` and relevant architecture docs, re-run verification, and stop only when the verdict is **`Clean`** (zero issues, all tests passing, zero doc drift).
