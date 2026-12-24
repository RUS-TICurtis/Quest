---
name: social-ui-patterns
description: Consolidated Flutter-native UI/UX skill combining anti-card edge-to-edge architecture, exact blueprints from WhatsApp, Telegram, Instagram, X, and Discord/Slack, and Flutter-translated design-engineering craft (concentric radii, optical alignment, spring motion, tabular typography, tonal contrast) layered over Quest's Satin Glass theme.
---

# Social UI Patterns & Design Engineering (Flutter-Native)

Single source of truth for **layout anatomy, component ergonomics, motion, and visual polish** across Quest.
For **color tokens & theme authority**, always defer to `flutter-ui-ux-aesthetic`, `lib/core/theme/app_colors.dart`, and `DESIGN.md`.

---

## 1. Anti-Card Edge-to-Edge Foundation (Consolidated from `messaging-native-ui`)

- **No Generic `Card()` Wrapping**: Never wrap list rows, settings items, chat tiles, profile sections, or feed posts inside `Card()` with elevation, `BoxShadow`, or rounded outer side margins.
- **Full-Bleed Canvas**: Sit directly on `colors.background` / `colors.surface` with `padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10)`.
- **Hairline Dividers**: Separate rows with `Divider(height: 0.5, thickness: 0.5, color: colors.border.withValues(alpha: 0.45))` — `indent: 76` on avatar rows, `indent: 16` on standard rows.
- **Tonal Separation Over Shadows**: Use `AppBar(elevation: 0)` and subtle tonal surface steps (`colors.surface` over `colors.background`) instead of `BoxShadow`.
- **Where Rounded Containers (`12–24dp`) ARE Allowed**:
  1. Chat message bubbles & media frames.
  2. Floating composer / search input pills.
  3. Compact badges, unread counters & action chips (`24–32dp` tall).
  4. Modal bottom sheets (top radius `20dp` + centered `36×4dp` drag handle pill).
  5. System event pills (`TODAY`, encryption notices).
- **Grouped Settings & Profile Sections**: Full-bleed `Container(color: colors.surface)` blocks separated by a `10–12dp` recessed `colors.background` band with `0.5dp` top/bottom hairlines and `13sp FontWeight.w600` headers (`EdgeInsets.fromLTRB(16, 16, 16, 6)`).

---

## 2. Social-App Pattern Blueprints (Mapped to Flutter)

### WhatsApp (Navigation, Chat List & Bubbles)
- **Bottom Navbar**: `NavigationBar` (`64–72dp` height) with active pill indicator (`width: 56, height: 32, borderRadius: 16`), outlined-to-filled icon weight transition, compact `12sp` label (`FontWeight.w600` active, `w500` inactive).
- **Chat List Rows**: Fixed `72–76dp` height, `54dp` circular avatar (`16dp` left margin), 2-line title + preview stack, right-aligned tabular timestamp + pill unread badge (`minWidth: 20, height: 20`).
- **Bubble Anatomy**: `CustomPainter` directional tail on the last consecutive message from a sender; tight `2dp` vertical gap within same-sender clusters, `8–10dp` between speakers; inline bottom-right timestamp + double-tick read receipt.
- **Composer Bar**: Floating pill `TextField` (`maxLines: 5`, `minLines: 1`, `TextCapitalization.sentences`), trailing camera/attach icons inside the pill, circular `44–48dp` mic-to-send `AnimatedSwitcher` button.

### Telegram (Sheets, Gestures & Chrome)
- **Glass Headers & Bars**: Subtle `BackdropFilter(filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16))` over translucent `colors.surface.withValues(alpha: 0.78)` with a `0.5dp` bottom hairline.
- **Hybrid Attachment Sheet**: `DraggableScrollableSheet` (`initialChildSize: 0.52`, `maxChildSize: 0.92`) with 3-column media grid, sticky modifier/caption bar, and bottom category tab bar.
- **Swipe-to-Reply**: Horizontal drag gesture clamped at `64dp` with spring snap-back (`SpringDescription`) and `HapticFeedback.lightImpact()` triggered once at threshold.
- **Context Menu & Pickers**: Anchored quick-reaction bar + clean action sheet over darkened blurred backdrop; tabbed emoji/GIF/sticker pickers with `44dp` underline `TabBar`.

### Instagram (Feed, Stories & Action Rails)
- **Stories Strip**: Horizontal `ListView` (`padding: 12..16`), `64–68dp` avatars with `2.5dp` gradient ring (`2dp` inner surface gap); muted `1dp` ring when viewed.
- **Story Viewer**: Top segmented progress bars (`2.5dp` tall, `3dp` gaps), tap left/right zones, long-press to pause, swipe down to dismiss.
- **Vertical Feed / Reels**: Full-bleed edge-to-edge media (`width: double.infinity`, zero horizontal margin), flush header & compact action bar above/below; on Reels, clean right-side icon rail (`24–28dp` icons with `tabularFigures` counts) and bottom-left metadata overlay over subtle bottom scrim.
- **Double-Tap Heart Burst**: Scale `0.4 → 1.15 → 1.0` spring pop + fade-out with `HapticFeedback.mediumImpact()`.

### X / Twitter (High-Density Timelines & Threading)
- **Feed Post Anatomy**: `40–44dp` left avatar column, flush right-column content (name + `@handle` + relative timestamp in one `Ellipsis` row), tight `4dp` gap to body text, media frame (`BorderRadius.circular(12)`), compact single-row action bar with `12–13sp` `tabularFigures` counts.
- **Reply Threading Lines**: `2dp` vertical connector line (`colors.border.withValues(alpha: 0.6)`) centered under the parent avatar connecting directly to the child avatar.
- **Minimal Composer**: Full-screen modal sheet with cancel/post header, avatar + borderless `TextField`, and keyboard-docked toolbar.

### Discord / Slack (Communities, Channels & Stage)
- **Channel List**: Compact `36–40dp` row height, `#` / speaker / lock prefix icon (`18dp`), bold `colors.textPrimary` for unread vs. muted `colors.textSecondary` for read, collapsible uppercase category headers (`11–12sp`, letterSpacing `0.6`).
- **Role Badges & Member Lists**: Compact `18–20dp` pill badges with tinted surface (`accent.withValues(alpha: 0.14)`) and `11sp w600` label; grouped online/offline member headers with `32–36dp` avatars and presence dot (`10dp` with `2dp` surface ring cutout).
- **Stage / Voice Tiles**: Clean `GridView` with `44–56dp` circular avatars, animated emerald speaking ring (`2.5dp`), and muted indicator badge pinned bottom-right.

---

## 3. Flutter Design Engineering Craft (Adapted from `jakubkrehel/skills`)

### `better-ui` (Geometry & Alignment)
- **Concentric Border Radii**: For nested rounded containers, keep `outerRadius = innerRadius + padding` (e.g., `16dp` card with `8dp` padding → `8dp` inner media/button radius).
- **Optical Alignment**: Nudge play/send/arrow icons `1–2dp` along their pointing axis inside circular buttons so they look centered visually, not just mathematically.
- **Touch Targets**: Minimum `44×44dp` (`48×48dp` recommended on Android) via `ConstrainedBox` / `InkWell` padding even when the visible icon is `20–24dp`.
- **Single-Axis Padding & Rhythm**: Stick to the `4dp` spacing grid (`4, 8, 12, 16, 20, 24, 32`).

### `better-motion` (Tactile Spring Physics)
- **Prefer Curves & Springs Over Linear**: Use `Curves.easeOutCubic` (`160–240ms`) for exits/fades and spring physics (`Curves.easeOutBack` or `SpringSimulation(mass: 1, stiffness: 320, damping: 24)`) for pop/sheet/reply settles.
- **State Transitions**: Wrap icon/count/CTA swaps in `AnimatedSwitcher` (`150–200ms`) combining `FadeTransition` + subtle `ScaleTransition(0.92 → 1.0)`.
- **Micro-Haptics**: Pair state changes with `HapticFeedback.selectionClick()` (tabs/chips/toggles), `lightImpact()` (swipes/nav), or `mediumImpact()` (send/like/long-press).
- **Respect Reduced Motion**: Check `MediaQuery.disableAnimationsOf(context)` for non-essential looping animations.

### `better-typography` (Readability & Numbers)
- **Tabular Figures**: Apply `fontFeatures: const [FontFeature.tabularFigures()]` on all timestamps, unread counts, XP totals, call timers, and engagement counters so digits never jitter horizontally.
- **Tracking & Line Height**: Tight negative tracking (`-0.2` to `-0.5`) on large display titles (`22sp+`), generous `1.35–1.45` height on body/chat text, crisp `1.1–1.2` height on single-line badges/buttons.
- **Text Casing**: `TextCapitalization.sentences` for all general text inputs; `TextCapitalization.words` for person-name fields only; `TextCapitalization.none` for email/password/handle inputs.

### `better-colors` (Tonal Depth & Contrast)
- **Alpha Layering Over Hard Greys**: Use `colors.textPrimary.withValues(alpha: ...)` for subtle overlays/hairlines (`0.06` hover/fill, `0.10–0.14` chips, `0.45` hairlines) so surfaces blend cleanly in both light and dark modes.
- **Avoid Pure `#000`/`#FFF` Clashes**: Prefer Quest's Midnight/Background dark tones and Satin Glass tinted surfaces (`context.colors`).
- **Accessible Contrast**: Maintain ≥ `4.5:1` contrast for body text and ≥ `3:1` for large labels and active icons.

---

## 4. Verification Checklist

1. Zero `Card()`, heavy `BoxShadow`, or boxed list rows.
2. All counters/timers use `FontFeature.tabularFigures()`.
3. Nested radii are concentric (`outer = inner + padding`).
4. All interactive actions have `44dp+` hit area + haptic feedback.
5. Respect `context.colors` for light/dark parity and verify with scoped `dart analyze`.
