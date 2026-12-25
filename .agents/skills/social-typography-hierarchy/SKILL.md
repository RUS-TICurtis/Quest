---
name: social-typography-hierarchy
description: Enforces a battle-tested typography scale, font-weight hierarchy, optical contrast, and visual object hierarchy inspired by Facebook, WhatsApp, Instagram, and Snapchat across Flutter and any UI language.
---

# Social-Grade Typography & Visual Object Hierarchy Skill

## Purpose
This skill governs all text styling, font weights, color contrast, spacing, and visual object prominence across the codebase. It synthesizes the high-legibility, zero-clutter design systems of **WhatsApp** (utility & scan speed), **Instagram** (media-first & clean type), **Facebook** (dense feed & clear separation), and **Snapchat** (bold focal actions & rounded clarity) into deterministic rules that apply to **any UI framework** and specifically to **Flutter**.

---

## 1. Fundamental Principles (Universal Across All Languages)

1. **System-Native Font Default (Zero-Bloat Rule):**
   - Always default to the platform’s native neo-grotesque sans-serif font (`SF Pro` on iOS/macOS, `Roboto` on Android, `Segoe UI` on Windows) unless a specific brand display font is explicitly required for headers or story overlays.
   - Never bundle heavy custom font files for body text; native fonts provide optimal hinting, kerning, and CJK/emoji fallback at zero app-size cost.
2. **Maximum 3 Weights Per Screen:**
   - Restrict weight usage on any single view to at most **three weights**:
     - **Regular (`400`):** Body copy, chat messages, feed captions, timestamps, helper text.
     - **Medium / Semi-Bold (`500`–`600`):** Sender names, list titles, section headers, tab labels, primary buttons, badges.
     - **Bold (`700`):** Screen/AppBar titles, hero metrics, active pill headers, primary modal titles.
   - **Ban** Thin (`100`), ExtraLight (`200`), Light (`300`), and Black (`900`) in standard UI—they fail legibility on mobile OLED screens and over translucent/glass surfaces.
3. **Strict 3-Tier Ink Contrast Hierarchy (Never Pure Black `#000000` on White):**
   - **Primary Ink (100% prominence):** `#111B21` (Light) / `#E9EDEF` (Dark) — Usernames, chat messages, primary titles.
   - **Secondary Ink (65–72% prominence):** `#54656F` / `#667781` (Light) / `#8696A0` (Dark) — Last message previews, subtitles, inactive tabs, captions.
   - **Tertiary / Metadata Ink (45–55% prominence):** `#8696A0` (Light) / `#667781` (Dark) — Timestamps (`2:14 PM`), read receipts, character counters, "Edited" tags.
4. **Tabular Figures (`tnum`) for Dynamic Numbers:**
   - Always enable `tabularFigures` (`fontVariant: ['tabular-nums']` / `FontFeature.tabularFigures()`) on timestamps, unread badge counts, media durations (`0:18`), file sizes (`2.4 MB`), and live timers so layout width never jitters as digits tick.
5. **Optical Line-Height (`height`) Scaling:**
   - **Display & Titles (`20px+`):** Tight line height (`1.15` to `1.25`) + slightly negative letter spacing (`-0.2px` to `-0.4px`).
   - **Body & Chat Messages (`14px–16px`):** Comfortable reading height (`1.35` to `1.45`) + neutral letter spacing (`0.0px`).
   - **Micro Labels & Badges (`10px–12px`):** Compact height (`1.15` to `1.25`) + slight positive tracking (`+0.1px` to `+0.3px`) for crisp small-scale legibility.

---

## 2. Canonical Type Scale (Cross-Platform Tokens)

Every text element in the codebase MUST map to one of these semantic tokens. **Raw inline font sizes (`fontSize: 15.5`) or ad-hoc weights are forbidden.**

| Semantic Token | Size | Weight | Line Height | Letter Spacing | Social App Archetype & Usage |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`displayHero`** | `28px` | `700` (Bold) | `1.15` | `-0.4px` | Onboarding headlines, empty-state hero titles, profile splash. |
| **`screenTitle`** | `20px–22px` | `700` (Bold) | `1.20` | `-0.3px` | Main tab headers (*"Chats"*, *"Updates"*, *"Instagram"* top bar). |
| **`sectionHeader`** | `16px–17px` | `600` (SemiBold) | `1.25` | `-0.15px` | Sub-screen AppBar titles, modal sheet titles, card headers. |
| **`entityTitle`** | `16px` | `600` (SemiBold) | `1.30` | `-0.1px` | Chat list contact name, feed author handle, setting row title. |
| **`bodyPrimary`** | `15px` | `400` (Regular) | `1.38` | `0.0px` | Chat bubble message text, composer input, primary descriptions. |
| **`bodyCompact`** | `14px` | `400` (Regular) | `1.38` | `0.0px` | Feed post captions, comment text, chat list last-message preview. |
| **`actionLabel`** | `14px` | `600` (SemiBold) | `1.20` | `0.0px` | Buttons, *"Follow"*, *"Reply"*, active filter pills, tab labels. |
| **`metaPrimary`** | `12px` | `500` (Medium) | `1.20` | `+0.1px` | Group sender names, quoted reply headers (`Sarah • Status`), status age. |
| **`metaTimestamp`** | `11px–12px` | `400` (Regular) | `1.15` | `+0.1px` | Bubble timestamps (`14:32`), chat row dates, *"2h ago"*. |
| **`microBadge`** | `10px–11px` | `700` (Bold) | `1.10` | `+0.2px` | Unread count pills (`3`), `HD` media pill, `LIVE` / `NEW` badges. |

---

## 3. Visual Object Hierarchy (Scannability & Spatial Rules)

When laying out any screen, card, list item, or overlay, enforce this strict **4-Level Visual Prominence Order** modeled after WhatsApp/Instagram/Snapchat:

### Level 1: Primary Focal Anchor (Immediate Eye Target)
- **What it is:** The media canvas (photo/video/story), active chat bubble stream, or primary user avatar (`48dp–56dp` in lists; `36dp` in headers).
- **Rule:** Gets maximum real estate, highest contrast, and cleanest surrounding margin (`12dp–16dp` outer horizontal gutters). Never crowd Level 1 objects with borders or heavy drop shadows.

### Level 2: Identity & Action Triggers (1-Second Scan)
- **What it is:** Entity title (`entityTitle`), unread ring/dot, primary CTA button (`Follow`, `Send`, `Reply`), or interactive reaction pills.
- **Rule:** Always positioned in predictable F-pattern / Z-pattern anchors:
  - **Top-Left:** Identity (Avatar + `entityTitle` stacked vertically above `bodyCompact` preview).
  - **Top-Right / Bottom-Right:** Status & Timestamp (`metaTimestamp` aligned to the baseline of `entityTitle`; `microBadge` unread pill aligned to the baseline of the preview line).
  - **Bottom-Center / Thumb Zone:** Primary input bar and floating action triggers.

### Level 3: Contextual Metadata & Secondary Controls
- **What it is:** Timestamps, delivery ticks, muted captions, quoted reply previews, duration/size pills (`0:18 • 2.4 MB`).
- **Rule:** Must use `Secondary Ink` or `Tertiary Ink` (or a `35–55%` dark translucent scrim pill when overlaid on photos/videos). Never compete visually with Level 1 or Level 2 weights.

### Level 4: Structural Dividers & Surfaces
- **What it is:** List separators, card containers, background surfaces.
- **Rule (Social App Minimalism):**
  - **Prefer whitespace and subtle surface tint shifts over 1px lines.**
  - When dividers are used in dense lists (like WhatsApp chats), inset them on the left to align strictly with the **start of the text column** (`leftInset = avatarSize + gap`, e.g., `76dp`), never edge-to-edge under the avatar.
  - Keep border radii consistent by object scale: `8dp–12dp` for inner quote boxes/thumbnails, `16dp–20dp` for chat bubbles and floating cards, `999dp` (stadium/pill) for chips, badges, and text inputs.

---

## 4. Media & Glass Overlay Text Rules (Stories, Statuses, Reels)
Whenever text renders over dynamic photos, videos, or translucent/glass surfaces (Snapchat/Instagram/WhatsApp Status style):
1. **Never place raw unbacked text over user-generated media.**
2. Always protect legibility using one of three patterns:
   - **Gradient Scrim:** Vertical linear gradient (`transparent` -> `rgba(0,0,0,0.65)`) anchored behind top headers and bottom captions.
   - **Translucent Pill:** Frosted/dark pill (`rgba(0,0,0,0.45)`, `borderRadius: 999`) for metadata badges (`0:18 • 2.4 MB`, `HD`, speaker names).
   - **Soft Text Shadow:** Subtle ambient shadow (`offset: (0, 1)`, `blurRadius: 4`, `color: rgba(0,0,0,0.55)`) for floating header titles over bright backgrounds.

---

## 5. Flutter Enforcement & Implementation Pattern

In Flutter codebases, **do not scatter `TextStyle(...)` constructors across widgets.** Enforce a single `ThemeExtension<AppTypography>` + `ThemeExtension<AppSemanticColors>` accessed via `context.typo` and `context.colors`:

```dart
import 'dart:ui';
import 'package:flutter/material.dart';

@immutable
class AppTypography extends ThemeExtension<AppTypography> {
  final TextStyle displayHero;
  final TextStyle screenTitle;
  final TextStyle sectionHeader;
  final TextStyle entityTitle;
  final TextStyle bodyPrimary;
  final TextStyle bodyCompact;
  final TextStyle actionLabel;
  final TextStyle metaPrimary;
  final TextStyle metaTimestamp;
  final TextStyle microBadge;

  const AppTypography({
    required this.displayHero,
    required this.screenTitle,
    required this.sectionHeader,
    required this.entityTitle,
    required this.bodyPrimary,
    required this.bodyCompact,
    required this.actionLabel,
    required this.metaPrimary,
    required this.metaTimestamp,
    required this.microBadge,
  });

  factory AppTypography.standard({
    required Color primaryInk,
    required Color secondaryInk,
    required Color tertiaryInk,
  }) {
    const tabular = [FontFeature.tabularFigures()];

    return AppTypography(
      displayHero: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 1.15,
        letterSpacing: -0.4,
        color: primaryInk,
      ),
      screenTitle: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        height: 1.20,
        letterSpacing: -0.3,
        color: primaryInk,
      ),
      sectionHeader: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.25,
        letterSpacing: -0.15,
        color: primaryInk,
      ),
      entityTitle: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.30,
        letterSpacing: -0.1,
        color: primaryInk,
      ),
      bodyPrimary: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.38,
        letterSpacing: 0.0,
        color: primaryInk,
      ),
      bodyCompact: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.38,
        letterSpacing: 0.0,
        color: secondaryInk,
      ),
      actionLabel: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.20,
        letterSpacing: 0.0,
        color: primaryInk,
      ),
      metaPrimary: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.20,
        letterSpacing: 0.1,
        color: secondaryInk,
      ),
      metaTimestamp: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w400,
        height: 1.15,
        letterSpacing: 0.1,
        fontFeatures: tabular,
        color: tertiaryInk,
      ),
      microBadge: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        height: 1.10,
        letterSpacing: 0.2,
        fontFeatures: tabular,
        color: Colors.white,
      ),
    );
  }

  @override
  AppTypography copyWith({
    TextStyle? displayHero,
    TextStyle? screenTitle,
    TextStyle? sectionHeader,
    TextStyle? entityTitle,
    TextStyle? bodyPrimary,
    TextStyle? bodyCompact,
    TextStyle? actionLabel,
    TextStyle? metaPrimary,
    TextStyle? metaTimestamp,
    TextStyle? microBadge,
  }) {
    return AppTypography(
      displayHero: displayHero ?? this.displayHero,
      screenTitle: screenTitle ?? this.screenTitle,
      sectionHeader: sectionHeader ?? this.sectionHeader,
      entityTitle: entityTitle ?? this.entityTitle,
      bodyPrimary: bodyPrimary ?? this.bodyPrimary,
      bodyCompact: bodyCompact ?? this.bodyCompact,
      actionLabel: actionLabel ?? this.actionLabel,
      metaPrimary: metaPrimary ?? this.metaPrimary,
      metaTimestamp: metaTimestamp ?? this.metaTimestamp,
      microBadge: microBadge ?? this.microBadge,
    );
  }

  @override
  AppTypography lerp(ThemeExtension<AppTypography>? other, double t) {
    if (other is! AppTypography) return this;
    return AppTypography(
      displayHero: TextStyle.lerp(displayHero, other.displayHero, t)!,
      screenTitle: TextStyle.lerp(screenTitle, other.screenTitle, t)!,
      sectionHeader: TextStyle.lerp(sectionHeader, other.sectionHeader, t)!,
      entityTitle: TextStyle.lerp(entityTitle, other.entityTitle, t)!,
      bodyPrimary: TextStyle.lerp(bodyPrimary, other.bodyPrimary, t)!,
      bodyCompact: TextStyle.lerp(bodyCompact, other.bodyCompact, t)!,
      actionLabel: TextStyle.lerp(actionLabel, other.actionLabel, t)!,
      metaPrimary: TextStyle.lerp(metaPrimary, other.metaPrimary, t)!,
      metaTimestamp: TextStyle.lerp(metaTimestamp, other.metaTimestamp, t)!,
      microBadge: TextStyle.lerp(microBadge, other.microBadge, t)!,
    );
  }
}

extension AppTypographyContext on BuildContext {
  AppTypography get typo => Theme.of(this).extension<AppTypography>()!;
}
```

## Mandatory Agent Checklist Before Writing UI Code

1. **No Hardcoded TextStyles:** Every `Text` widget must reference `context.typo.<token>` (using `.copyWith(color: ...)` only for semantic accents like brand green, unread highlight, or destructive red).
2. **Overflow & Ellipsis Discipline:** Single-line titles (`entityTitle`, `screenTitle`) must always specify `maxLines: 1, overflow: TextOverflow.ellipsis`. Previews (`bodyCompact`) must specify `maxLines: 1` or `2` with `TextOverflow.ellipsis`.
3. **Dynamic Text Scaling Safety:** Test layouts against `MediaQuery.textScalerOf(context)` up to `1.3x`—never constrain text rows with rigid `SizedBox(height: ...)` wrappers that clip ascenders/descenders.
4. **Inset Dividers Only:** In scrollable feeds and chat lists, align dividers to the text start offset, never under leading avatars.
