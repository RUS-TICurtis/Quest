---
trigger: always_on
description: Blocks feature/app code generation until state management and local database choices are evaluated and locked in based on the project's language, platform, and scope.
---

# Mandatory Pre-Code Architecture Selection Gate

Before writing application code, installing packages, or scaffolding folders for any new project or uninitialized module:

1. **Inspect Existing Stack First:** Check the project manifest (`pubspec.yaml`, `package.json`, `Cargo.toml`, `build.gradle`, `pyproject.toml`, `Package.swift`, etc.) or existing `ARCHITECTURE.md` / ADR files.
   - If state management and local persistence are **already established**, respect and follow them without proposing replacements unless explicitly asked to migrate.
2. **Stop & Run the Scope Audit (When Undecided):** If either **State Management** or **Local Database / Persistence** has not yet been decided for the project:
   - **Do NOT write application code yet.**
   - Load and execute `.agents/skills/universal-stack-selector/SKILL.md`.
   - Ask the user **3–5 concise scope questions** (scale, offline-first needs, relational vs. key-value data, sync complexity, target platforms/hardware constraints).
   - Present a **recommended primary pick + 1 lightweight alternative** with trade-offs tailored to their exact language and scope, and wait for confirmation before scaffolding.
3. **Record the Decision:** Once approved, log the chosen stack briefly in `ARCHITECTURE.md` (or `.agents/project-stack.md`) so future sessions bypass this gate automatically.
