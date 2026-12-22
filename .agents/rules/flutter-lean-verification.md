# Enforce Flutter Lean Verification

**CRITICAL INSTRUCTION FOR ALL AGENTS:**
Follow `flutter-lean-verification` (`.agents/skills/flutter-lean-verification/SKILL.md`) on every task to prevent 8GB RAM thrashing, wasted tokens, and slow verification loops.

## Mandatory Guardrails:
1. **Never run heavy builds automatically**: Do not run `flutter build`, `flutter run`, or Gradle/CMake tasks without explicit user permission.
2. **Sequential heavy Dart commands**: Never run `dart analyze`, `flutter test`, or `build_runner` in parallel.
3. **Scoped verification**: Run `dart analyze` on the modified file(s) or feature folder only, and `flutter test --no-pub` on relevant existing tests only.
4. **Filtered `build_runner`**: Only run codegen when `@riverpod`, Drift tables/databases, or DAOs change, and always pass `--build-filter`.
5. **Lean reads & terse output**: Use targeted line-range reads, skip generated/heavy folders (`*.g.dart`, `*.freezed.dart`, `build/`, `.dart_tool/`), and keep responses concise.
