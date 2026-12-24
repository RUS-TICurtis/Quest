# Enforce Social UI Patterns & Design Engineering Craft

**CRITICAL INSTRUCTION FOR ALL AGENTS:**
Whenever building or editing Flutter UI screens and widgets, follow `.agents/skills/social-ui-patterns/SKILL.md` (which consolidates `messaging-native-ui` and Flutter-translated `jakubkrehel/skills` craft). Keep `flutter-ui-ux-aesthetic` + `lib/core/theme/app_colors.dart` as the Satin Glass color/theme authority.

- **Anti-card edge-to-edge layout**: No generic `Card()` wrappers, `BoxShadow`, or boxed list borders. Use full-bleed `colors.surface` / `colors.background` blocks, `0.5dp` hairline `Divider`s (`indent: 76` avatar rows, `indent: 16` standard rows), `10–12dp` recessed section bands, and `AppBar(elevation: 0)`.
- **Social-app anatomy**: Match WhatsApp (navbar pill + bubble tails/receipts), Telegram (glass headers, `DraggableScrollableSheet` + `36×4dp` drag handle, swipe-to-reply), Instagram (edge-to-edge feed/stories + double-tap heart burst), X (dense timeline + `2dp` thread lines), and Discord/Slack (compact `#` channels, role pills, stage speaking rings).
- **Design engineering**: Concentric nested border radii (`outer = inner + padding`), optical icon alignment, `44dp+` touch targets, spring/cubic transitions + `HapticFeedback`, `FontFeature.tabularFigures()` on all numbers/timers/counters, and alpha-layered tonal contrast (`context.colors`).
- **TextField casing**: `TextCapitalization.sentences` by default; `.words` for person-name fields only; `.none` for email/password/handle fields.
