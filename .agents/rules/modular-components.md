# Enforce Modularization & Strict 650-Line Ceiling

**CRITICAL INSTRUCTION FOR ALL AGENTS:**
Whenever implementing features, UI views, business logic, or refactoring existing code in this repository, you **MUST** follow `.agents/skills/modular-components/SKILL.md`:

1. **Strict 650-Line Ceiling**: Every `.dart` file (including services, repositories, and providers) must remain strictly under **650 lines** (450 lines = soft warning). Run `pwsh -File tool/check_line_limits.ps1 -TargetPath <modified_folder>` before finishing any edit.
2. **One Public Widget Per File**: Expose one primary public widget per UI file. Keep private helper widgets under ~60 lines and strictly coupled to the parent.
3. **No `_buildX()` Helper Methods**: Never create private `Widget _buildSomething()` methods to bypass line counts—extract them into standalone `StatelessWidget` / `ConsumerWidget` classes in dedicated files under `presentation/widgets/` or `lib/core/widgets/`.
4. **Separate Logic & Models**: Keep heavy state manipulation, API calls, and data mappers in `data/` or `domain/`, not inside UI widgets.
5. **Clean Imports**: Use clean package imports with zero unused imports and verify with `flutter analyze`.
