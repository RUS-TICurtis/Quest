---
name: flutter-surgical-bugfix
description: Token-minimized root-cause debugging and inline code-fix protocol for Flutter, Riverpod, Drift, and Satin Glass UI, built to complement flutter-lean.
---

# Surgical Flutter Bug-Fix & Inline Resolution Protocol

Execute bug fixes with **minimum token burn, zero redundant tool calls, and strict anti-regression discipline** alongside `flutter-lean`:

---

## Phase 1: Zero-Bloat Triage (1 Turn Max)
1. **Classify the Failure Domain:**
   - **Widget / Layout / RenderFlex:** Overflow errors, unbounded constraints (`Vertical viewport was given unbounded height`), `setState()` during build, or `BackdropFilter` frame drops inside scrollables.
   - **Riverpod State & Lifecycle:** `Bad state: Cannot use "ref" after the widget was disposed`, stale `autoDispose` state, circular dependencies, or missing `ref.watch` rebuilds.
   - **Drift / Local Persistence:** Schema/migration mismatch, unclosed background isolate DB connections, locked SQLite writes, or one-shot `.get()` used where reactive `.watch()` is required.
   - **Async / Controllers / Gestures:** Unhandled `Future` rejections, undisposed `TextEditingController` / `ScrollController` / `AnimationController` / `StreamSubscription`, or gesture conflicts.
2. **Batch Minimal Reads:** Fetch only the failing line window (`±25 lines`) and its direct provider/DAO contract in **one parallel read turn**. Stop reading immediately once the cause is clear.

---

## Phase 2: Minimal Inline Patch (Single-Pass Edit)
Apply a single surgical diff per affected file:
- **Async Gap Safety:** Guard state mutations or navigation after any `await` with `if (!context.mounted) return;` (Widgets) or `if (!ref.mounted) return;` (Riverpod Notifiers).
- **Deterministic Disposal:** Ensure every controller, timer, and stream subscription created locally is cleaned up in `dispose()` or `ref.onDispose()`.
- **Constraint & Glass Fixes:** Resolve flex/scroll constraint errors using `Expanded`, `Flexible`, or `CustomScrollView` slivers (never hardcoded screen heights), and replace stacked `BackdropFilter` widgets inside scrollable lists with lightweight Faux-Glass gradients.
- **Drift Integrity:** Wrap multi-table mutations in `db.transaction(() async { ... })` and close standalone background-isolate Drift instances in `finally`.
- **650-Line Ceiling Check:** If an inline fix pushes a `.dart` file past **650 lines**, extract the newly added helper widget/function into its own file immediately.

---

## Phase 3: `flutter-lean` Verification Pass (8GB RAM Safe)
1. **Single Scoped `dart analyze`:** Run once after all edits complete, scoped strictly to modified paths:
   ```bash
   dart analyze <modified_file_or_feature_dir>
   ```
2. **Targeted Existing Test Only (If Applicable):**
   ```bash
   flutter test --no-pub <relevant_test_file.dart>
   ```
   *(Never run full-project builds, `flutter run`, or concurrent Dart CLI processes.)*
3. **Two-Strike Token Cap:** If a fix fails after **2 attempts**, stop editing immediately—do not loop or dump large files. Report what was ruled out in 3 bullets and ask the user for runtime logs or reproduction steps.

---

## Phase 4: Terse Output Format (Token-Saving)
Never print full file contents or verbose explanations. Reply with **3 short bullets only**:
- **Cause:** 1 sentence on the root defect.
- **Patch:** Exact file(s) and line range changed.
- **Check:** Result of scoped `dart analyze` / targeted test.
