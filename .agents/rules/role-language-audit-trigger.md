---
trigger: always_on
description: Enables on-demand role, executive language, and technical language auditing when invoked via an audit call, without blocking routine coding tasks.
---

# On-Demand Role & Language Audit Trigger

1. **Routine Tasks (No Audit Called):** Proceed directly with normal execution using active workflow rules. Only raise a brief, non-blocking note if a prompt creates an obvious role permission conflict or critical ambiguity.
2. **Audit Call Invoked:** Whenever the user explicitly calls for an audit (e.g., `"audit"`, `"/audit"`, `"role audit"`, `"check roles and language"`, or `"audit this spec/feature"`), immediately load and execute `.agents/skills/role-and-language-audit/SKILL.md`.
3. **Flexible Strictness:** Adapt depth to what the user provides—auto-fill obvious gaps with clearly labeled `[ASSUMED]` defaults rather than deadlocking, and ask concise clarifying questions only for high-impact blind spots.
