---
name: modular-components
description: Enforces a strict 650-line ceiling on Dart files (450-line soft warning), one public widget per file, and mandates extracting reusable widgets, controllers, and utilities into separate files.
---

# Flutter Modular Architecture & Component Decomposition

## Core Rules

1. **Strict 650-Line Ceiling**: Every `.dart` file (including services, repositories, and providers) must remain strictly under **650 lines** (including imports, comments, and whitespace). Treat **450 lines** as a soft warning threshold to begin planning extraction. Verify with `pwsh -File tool/check_line_limits.ps1 -TargetPath <modified_folder>`.
2. **Proactive Decomposition**: Never allow a single screen or feature file to accumulate massive, deeply nested `build()` methods. Split complex UI trees into distinct, single-responsibility widget files.
3. **One Public Widget Per File**: Each UI file should generally expose only one primary public `StatelessWidget` or `StatefulWidget` (or `ConsumerWidget`). Private helper widgets (`_MyHelperWidget`) are acceptable only if they are under ~60 lines and strictly coupled to that parent.
4. **Extract Reusable Components**: Whenever a UI pattern, card, button, input field, badge, or layout wrapper is used more than once—or is generic enough to be reused across features—extract it into a shared widget file rather than duplicating code or passing complex boolean flags.

## Extraction & Refactoring Guidelines

### 1. UI & Widget Extraction
- **Deeply Nested `build()` Methods**: If a `build()` method exceeds 80–100 lines or nests deeper than 4–5 widget levels, extract logical sections (headers, list items, bottom sheets, action bars) into standalone widget files.
- **Helper Methods vs. Widget Classes**: Do not create private `Widget _buildSomething()` methods inside a `State` or `StatelessWidget` class to bypass line counts. Always convert them into proper `StatelessWidget` / `ConsumerWidget` classes in their own files so Flutter can optimize rebuilds and keep files small.
- **Parameterized Reusability**: Pass data and callbacks (`VoidCallback`, `ValueChanged<T>`) via clean `final` constructor parameters rather than coupling child widgets directly to parent state.

### 2. Logic, Models & Constants Separation
- **Business Logic & State**: Never mix heavy state manipulation, API calls, or complex stream transformations inside UI widget files. Move them into dedicated controllers, providers, or notifiers.
- **Data Models & Enums**: Keep DTOs, domain models, and enums in dedicated files under `data/models/` or `domain/`.
- **Constants, Strings & Styling**: Extract hardcoded strings, magic numbers, custom `BoxDecoration`s, and `TextStyle` definitions into theme extensions or constant files.

## Recommended Directory Structure

```text
lib/
├── core/
│   ├── theme/                  # AppColors, AppTextStyles, ThemeData
│   ├── utils/                  # Formatters, validators, extensions
│   └── widgets/                # App-wide reusable components
└── features/
    └── <domain>/<feature>/
        ├── data/               # Repositories, providers, models/
        ├── domain/             # Pure domain logic, helpers, enums
        └── presentation/
            ├── screens/        # Top-level route scaffolds (thin composition layers)
            └── widgets/        # Feature-specific sub-widgets (cards, headers, sheets)
```

## Agent Execution Workflow

1. **Before Writing Code**: Plan the file breakdown first. Create separate files for headers, list items, and modal sheets from the start rather than writing one monolithic file and splitting later.
2. **During Edits**: Before finishing any task on an existing `.dart` file, check its total line count. If adding code pushes the file over 600 lines, immediately extract a logical sub-widget or helper class into a new file and import it.
3. **Barrel Files (Optional)**: When a feature's `widgets/` folder grows past 4–5 files, add a `<feature>_widgets.dart` barrel file to keep imports clean.
