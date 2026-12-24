---
trigger: always_on
description: Prevents adding redundant or bloated third-party packages when native SDKs, existing project dependencies, or a small modular helper file (<120 lines) can achieve the same result cleanly.
---

# Lean Dependency & Zero-Bloat Package Guard

Before adding any new package to `pubspec.yaml` (or `package.json`, `Cargo.toml`, etc.) or running `pub add` / `install`:

1. **Native First, Existing Stack Second:** Always check if the language standard library, Flutter/platform SDK, or an **already-installed dependency** in the project already solves the requirement.
2. **The "< 120 Lines" Build-vs-Install Rule:** Never install a third-party package for simple UI widgets, string/date formatting, debounce/throttle helpers, basic validators, gradients/glassmorphism, simple local caching, or lightweight animations that can be written cleanly in a single modular helper file (`< 120` lines).
3. **App Size & 8GB RAM Protection:** Avoid packages that pull heavy native binaries, large bundled fonts/assets, or extra `build_runner` codegen overhead unless strictly justified.
4. **Mandatory Approval Gate:** Never run `flutter pub add` or edit `pubspec.yaml` silently. If a package is genuinely warranted, load `.agents/skills/lean-dependency-auditor/SKILL.md`, present the **Native/Custom Code vs. Package** trade-off, and wait for user approval.
