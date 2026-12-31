---
trigger: always_on
description: Enforces a fast, evidence-based post-change self-audit after multi-file edits and governs closed-loop "audit" / "audit-fix" passes across all projects.
---

# Post-Change Audit & Audit-Fix Guard

After completing any multi-file change—or whenever the user requests `"audit"`, `"audit these changes"`, or `"audit-fix"`:

1. **Verify End-to-End Wiring (No Half-Wired Features):** Confirm every new route parameter, callback, provider, or config flag is both *sent* by callers and *consumed* by targets (e.g., query params read in router + screen).
2. **Analyze Every Touched File:** Never claim a clean pass if any modified file was excluded from static analysis or tests. Run scoped `dart analyze` / linter / syntax parser across **all** changed files.
3. **Check for Bloat, Side Effects & Stale Artifacts:** Audit for unintended binary/asset bloat (e.g., disabled tree-shaking, heavy new dependencies, accumulated build outputs) and dead imports/comments.
4. **Sync Living Docs & Tests:** Confirm new widgets/behaviors have targeted tests and `docs/CHANGELOG.md` / architecture docs reflect the final state—not an earlier draft.
5. **Load Full Runbook on Audit-Fix Calls:** Load `.agents/skills/post-change-audit-fix/SKILL.md` whenever running a dedicated post-change audit or closed-loop `audit-fix` pass.
