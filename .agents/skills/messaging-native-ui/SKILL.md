---
name: messaging-native-ui
description: Enforces flat, edge-to-edge, high-density mobile UI architecture (WhatsApp, Telegram, Instagram) and eliminates generic carded dashboard layouts, nested Card widgets, heavy drop shadows, and boxed list sections in Quest's Flutter codebase.
---

# Messaging-Native UI Skill (Anti-Card, Edge-to-Edge)

Use this skill for all existing and future Flutter UI code in Quest. It replaces generic, overly "carded" dashboard layouts with the flat, edge-to-edge, high-density mobile UI architecture used by WhatsApp, Telegram, and Instagram.

## 1. Anti-Card & Surface Hierarchy Rules (Core Philosophy)

- **Ban Generic Card Wrapping**: Never wrap list rows, settings items, chat tiles, profile sections, or feed posts inside `Card()` widgets with elevation, drop shadows, or rounded outer margins.
- **Edge-to-Edge Canvas**: Screens must sit directly on the base scaffold surface (`colors.background` / `#0B141A` / `#121B22` in dark mode; `#FFFFFF` in light mode) with full-bleed horizontal rows (`padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10)`).
- **Hairline Dividers Over Boxed Borders**: Separate list items and settings rows using `0.5dp` hairline dividers (`Divider(height: 0.5, thickness: 0.5, color: colors.border.withValues(alpha: 0.45))`) indented to align with the text column (`indent: 76` on avatar rows, `indent: 16` on standard rows)—never by putting boxes around each row.
- **Tonal Elevation Instead of Shadows**: Differentiate structural zones (AppBar, Bottom Sheet, Composer Pill, Pinned Banner) using subtle tonal surface shifts (`colors.surface` over `colors.background`, e.g., `#1F2C34` over `#121B22`) rather than `BoxShadow` or `Material(elevation: ...)`.
- **When Containers/Pills ARE Allowed**: Reserve rounded containers (`BorderRadius.circular(12..24)`) strictly for:
  1. Chat message bubbles & media frames.
  2. Floating text-input pills & search bars.
  3. Compact status badges, unread counters, and action chips (height: `24–32dp`).
  4. Modal bottom sheets (top radius `20dp`) and system event pills (`TODAY`, Encryption notice).

## 2. Screen-Specific Layout Blueprints

- **Chat & Feed Lists (Telegram / WhatsApp Density)**:
  - Fixed `72dp–76dp` row height for chat list items; `54dp` circular avatar on the left (`16dp` left margin); 2-line title/subtitle stack; right-aligned timestamp + compact pill badge.
  - For visual feeds (Instagram / Channel style), use full-bleed edge-to-edge media (`width: double.infinity`, zero horizontal margin) with flush header and action bars directly above and below the media.
- **Settings & Profile Screens (Telegram / WhatsApp Style)**:
  - Group related `ListTile` / custom row items into full-bleed flat sections separated by a `10dp–12dp` recessed background band (`colors.background` or `#090E12`) with `0.5dp` top/bottom hairlines—never floating rounded cards with side margins.
  - Section headers use compact, colored/muted `13sp FontWeight.w600` labels (`padding: EdgeInsets.fromLTRB(16, 16, 16, 6)`).
- **Modals & Drawers (Instagram / Telegram Bottom Sheets)**:
  - Prefer `DraggableScrollableSheet` / `showModalBottomSheet` with a centered `36×4dp` drag handle pill over centered `AlertDialog` boxes for pickers, comments, reactions, and share menus.
- **Navigation & Tabs**:
  - Use underline-indicator `TabBar`s (`44dp` height) with `0.5dp` bottom borders (Telegram Folder / Instagram Profile style) rather than bulky segmented button boxes.

## 3. Code Audit & Refactoring Checklist

1. Scan UI widgets for unnecessary `Card`, `BoxShadow`, `elevation > 0`, and padded `Container(decoration: BoxDecoration(borderRadius: ..., border: ...))` wrappers around list items or settings sections.
2. Replace boxed sections with full-bleed `Container(color: colors.surface)` blocks, `0.5dp` indented `Divider`s, and `10dp–12dp` recessed section divider bands.
3. Keep all business logic, haptics, Riverpod state, and navigation completely intact.
4. Respect Quest theme tokens (`context.colors`) for full light/dark parity.
5. Verify with `flutter analyze` (zero errors, zero warnings).
