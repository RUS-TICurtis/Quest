---
name: flutter-lean-workflow
description: Enforces minimal token/tool-call overhead across codebase reading, writing, and editing, paired with 8GB RAM-safe sequential execution, zero unapproved builds, and scoped Riverpod/Drift analysis and testing.
---

# Flutter Lean Workflow

## 1. Hardware, Quota & Execution Guardrails (8GB RAM & Rate-Limit Safe)

- **NEVER Run Heavy Builds Automatically**: Do not execute `flutter build` (`apk`, `appbundle`, `web`, `windows`, `linux`, `macos`), `flutter run`, or Gradle/CMake tasks. On an 8GB RAM machine, these cause severe memory thrashing and swap freezes. If a build is strictly necessary, stop and ask the user for permission first.
- **No Concurrent Heavy Dart Processes**: Never run `dart analyze`, `flutter test`, and `build_runner` in parallel. Execute heavy CLI commands sequentially—one at a time—to avoid spawning multiple competing Dart VM isolates.
- **Minimize Round-Trips & Context Bloat**: Batch file discovery and reads upfront, apply all planned edits for a subtask in a single pass, and run verification once at the end rather than after every individual file edit.
- **Terse Communication**: Keep responses to 1–3 concise sentences unless explaining a critical trade-off. Never echo full file contents in chat explanations.

## 2. Lean Codebase Reading Rules

- **Search Symbols Before Opening Files**: Use targeted `grep` / symbol searches to locate exact class definitions, Riverpod providers, or Drift DAOs before reading files—never traverse directories blindly.
- **Line-Range Reads Over Full-File Reads**: Read only the relevant line slice (e.g., imports + target method/widget) rather than dumping entire large files into context.
- **Batch Multi-File Reads**: When a task requires inspecting 2–4 related files (e.g., a Drift table, DAO, and provider), read them together in a single parallel tool turn instead of sequential one-by-one reads.
- **Skip Generated & Heavy Folders**: Never read or inspect `*.g.dart`, `*.freezed.dart`, `pubspec.lock`, `.dart_tool/`, `build/`, or native platform folders (`android/`, `ios/`, `windows/`) unless explicitly debugging a codegen or config error.
- **Stop Reading Once Sufficient**: As soon as you have the required constructor signature, DAO query, or provider type, begin writing—do not read unrelated files "just in case."

## 3. Lean Codebase Writing & Editing Rules

- **Targeted Diffs Over Full-File Rewrites**: When modifying existing `.dart` files, apply surgical block/line replacements rather than overwriting the entire file.
- **Single-Pass Edits Per File**: Plan all required imports, class updates, and method edits for a file upfront and apply them together—never make multiple sequential edit calls to the same file for one subtask.
- **Write Self-Contained, Idiomatic Code First Time**: Match existing project naming, Riverpod annotations, and Drift conventions on the first write so follow-up "cleanup" or formatting passes aren't needed.
- **Reuse Before Creating**: Check existing `core/` or shared feature folders with a single directory listing before creating duplicate helpers, extensions, or widgets.
- **No Unsolicited File Churn**: Do not create extra READMEs, example files, barrel exports, or test files unless explicitly requested by the user.

## 4. Riverpod, Drift & Verification Workflow

- **Scoped `dart analyze` (Primary Check)**: Always target only the modified file(s) or feature folder instead of scanning the entire project:
  ```bash
  dart analyze lib/features/<feature>/
  ```
- **Targeted `flutter test --no-pub`**: Run only existing unit, DAO, or provider tests relevant to your edits. Never run the entire `test/` suite during routine work, and do not generate new widget tests unless explicitly requested:
  ```bash
  flutter test --no-pub test/features/<feature>/<target>_test.dart
  ```
- **Filtered `build_runner` (Riverpod & Drift Only)**: Run code generation only when `@riverpod` annotations, Drift `@DriftDatabase` / `Table` schemas, or DAOs are added or modified. Always use `--build-filter` to keep RAM usage low and execution fast:
  ```bash
  dart run build_runner build --delete-conflicting-outputs --build-filter="lib/features/<feature>/**"
  ```
  (For database schema changes in `core/database/`, filter specifically to `"lib/core/database/**"`.)
