# Enforce TextField & TextFormField Standards

**CRITICAL INSTRUCTION FOR ALL AGENTS:**
Whenever adding or editing any `TextField` or `TextFormField` in Quest, align with `.agents/rules/social-ui-patterns.md`, `.agents/rules/clean-ux-copy.md`, and Quest's Satin Glass tokens (`context.colors`):

## 1. Capitalization (Mandatory)
- **Default (`TextCapitalization.sentences`)**: Use for all general text inputs (messages, captions, bios, comments, titles, descriptions, search bars, event/stage/beacon details, status notes).
- **Person Names Only (`TextCapitalization.words`)**: Reserve exclusively for human name fields (onboarding display name, signup full name, profile/settings full name).
- **Identifiers & Secrets (`TextCapitalization.none`)**: Required for emails, passwords, usernames, `@handles`, invite codes, and URLs. Pair with `autocorrect: false` and `enableSuggestions: false` where appropriate.

## 2. Geometry, Surfaces & Anti-Card Polish
- **Floating Pills vs. Flat Form Rows**:
  - Chat composers & search bars use flat tonal pills (`colors.surface` or `colors.textPrimary.withValues(alpha: 0.06)`, `BorderRadius.circular(20..24)`, zero `BoxShadow`).
  - Settings/profile form rows sit edge-to-edge on `colors.surface` separated by `0.5dp` hairline `Divider`s — never wrapped in `Card()` or nested bordered boxes.
- **Concentric Radii & Optical Alignment**: Nested suffix/prefix chips or icon buttons obey `outerRadius = innerRadius + padding`, with icons nudged `1–2dp` optically where needed.
- **Touch Targets**: Prefix/suffix icon buttons (`clear`, `eye` toggle, `attach`, `send`) must keep a `44×44dp` minimum hit area (`48×48dp` recommended on Android) and trigger `HapticFeedback.selectionClick()` or `lightImpact()`.

## 3. Typography, Counters & Copy
- **Body & Cursor**: Keep line height readable (`1.35–1.45` for multiline inputs) and use `context.colors.textPrimary` / `textSecondary` / `questBlue` cursor so light and dark themes retain `≥ 4.5:1` contrast.
- **Tabular Counters**: Character limits, timers, or numeric badges inside/beside fields use `fontFeatures: const [FontFeature.tabularFigures()]`.
- **Clean Microcopy**: Keep `hintText`, `labelText`, and validator messages short, human, and jargon-free (e.g., `"Write a message…"`, `"Name can't be empty"` — zero backend/protocol terms).

## 4. Keyboard, Focus & Motion
- **Smart Keyboard & Actions**: Set matching `keyboardType` (`emailAddress`, `url`, `number`, `multiline`) and `textInputAction` (`next`, `done`, `search`, `send`).
- **Multiline Growth**: Composers set `minLines: 1, maxLines: 5` (never unbounded growth) and keep bottom mode/action bars pinned where appropriate (`resizeToAvoidBottomInset: false` on camera/canvas editors).
- **Smooth Transitions**: Wrap trailing mic↔send or clear↔hidden swaps in `AnimatedSwitcher` (`150–200ms`, `FadeTransition` + subtle `ScaleTransition(0.92 → 1.0)`).
- **Focus & Errors**: Highlight focused states with a crisp `1–1.5dp` tonal/accent border (`colors.questBlue`) and inline validation error text (`colors.crimson`) directly beneath the field rather than popping modal alerts.
- **Disposal**: Every `TextEditingController` and `FocusNode` created in a `State` must be disposed in `dispose()`.

## 5. Canonical Visual Design & States (Exact Specs)
- **Three Approved Variants** (no arbitrary 1-off styles):
  1. **Floating Pill (Chat Composer / Media Caption)**:
     - Fill: `colors.surface` (or `colors.textPrimary.withValues(alpha: 0.08)` on glass/media overlays), `filled: true`, `BorderRadius.circular(24)`.
     - Padding: `EdgeInsets.symmetric(horizontal: 16, vertical: 10)`, `minHeight: 44dp`.
     - Border: `BorderSide.none` when idle (or `0.5dp` `colors.border.withValues(alpha: 0.35)` on bright surfaces); `1.0dp` `colors.questBlue.withValues(alpha: 0.5)` when focused.
  2. **Search Pill**:
     - Fill: `colors.textPrimary.withValues(alpha: 0.06)`, `BorderRadius.circular(12..20)`, `height: 40–44dp`, zero border when idle.
     - Leading icon: `18–20dp` `LucideIcons.search` in `colors.textSecondary`; trailing clear `X` button (`AnimatedSwitcher`) only when non-empty.
  3. **Flat Form Field (`TextFormField` in Onboarding / Auth / Profile / Settings)**:
     - Sits edge-to-edge on `colors.surface` with `contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14)` and `0.5dp` hairline `Divider`s (`indent: 16`) between stacked rows — no floating rounded box per field.
     - Standalone auth/modal fields (when not inside a grouped list): `filled: true`, `fillColor: colors.textPrimary.withValues(alpha: 0.05)`, `BorderRadius.circular(12)`, idle border `1.0dp` `colors.border.withValues(alpha: 0.5)`.
- **Typography & Color Tokens**:
  - Input text: `15–16sp`, `FontWeight.w400`, `color: colors.textPrimary`.
  - Hint / placeholder: `15sp`, `FontWeight.w400`, `color: colors.textMuted` (single line, `overflow: TextOverflow.ellipsis`).
  - Label (form fields): `13sp`, `FontWeight.w600`, `color: colors.textSecondary` (turns `colors.questBlue` on focus).
  - Cursor: `cursorColor: colors.questBlue`, `cursorWidth: 2.0`, `cursorRadius: Radius.circular(1)`.
- **Interactive States**:
  - **Idle**: Tonal fill + hairline or no border; calm, low visual noise.
  - **Focused**: `1.5dp` `colors.questBlue` border (or subtle tinted bottom hairline on flat rows) — never thick neon glows or drop shadows.
  - **Error**: `1.5dp` `colors.crimson` border + compact `12sp` inline error text (`colors.crimson`) `4dp` below the field.
  - **Disabled / Read-only**: `colors.textMuted` text and `0.5` opacity fill/icons (e.g., locked account email).
