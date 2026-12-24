---
name: flutter-ui-ux-aesthetic
description: Anchors the app in a warm, satin glassmorphic foundation while prompting the user to select from 5 complementary UI/UX aesthetic modes per screen or feature to keep the experience fresh, rich, and user-friendly.
---

# Flutter UI/UX Aesthetic — Satin Glassmorphic & 5 Complementary Modes

## 1. Core Baseline (Always Active)

The app's foundational visual identity is **Satin / Warm Glassmorphic**—never cold, sterile, or icy:
- **Warm Milky Translucency**: Anchor glass surfaces in warm whites and alabaster (`#FAF9F6`, `#FFFFFF` at 75%–88% opacity) with soft blur (`sigma: 8–14`) and 1px specular top-left highlight borders.
- **GPU & Frame-Rate Safety**: Use real `BackdropFilter` only on stationary chrome (floating navbars, modal sheets, pinned headers). Inside scrollable `ListView` / `GridView` items, use lightweight translucent gradient containers ("Faux-Glass") to preserve smooth 60/120fps scrolling.
- **Squircle Geometry & Ergonomics**: Prefer `ContinuousRectangleBorder` corners, 4.5:1+ text contrast, and thumb-friendly lower-screen action placement.

## 2. Mandatory Variation Prompt (Preventing Visual Monotony)

When building a new screen, feature module, or major component—unless the user has already specified a mode—ask the user which of the **5 complementary UI/UX variations** to blend with the Satin Glass baseline for that specific context:

1. **Tactile Bento Grid (Structured & Scannable)**: Modular asymmetric cards with crisp 1px warm borders, clear metric/data hierarchy, and high scannability—ideal for dashboards, profiles, and settings.
2. **Soft Tactile Depth (Refined Neumorphic)**: Monochromatic warm surfaces with paired directional shadows, recessed input wells, and physical pill switches—ideal for media players, toggles, and interactive controls.
3. **Organic Editorial (Expressive & Storytelling)**: Bold display/serif headers paired with clean sans-serif body copy, generous whitespace, and warm earthy/pastel accents—ideal for onboarding, feeds, stories, and discovery screens.
4. **Spatial Layered Depth (Fluid & Sheet-Driven)**: Floating pill navigation, stacked bottom sheets with background scale-down transitions, and spring physics—ideal for creation flows, drawers, and multi-step actions.
5. **Atmospheric Ambient Glow (Luminous & Immersive)**: Subtle, slow-moving or radial mesh color blooms behind milky glass cards to create emotional warmth and depth—ideal for hero cards, live states, and empty/celebration screens.

## 3. Cohesion & Implementation Rules

- **Blend, Don't Clash**: Treat the selected option (1–5) as a surface and layout accent layered onto the Satin Glass baseline—always retain the core color palette, typography scale, and squircle radii across screens so the app feels unified rather than fragmented.
- **Tokenized `ThemeExtension`**: Keep blur sigmas, surface opacities, shadow pairs, and border gradients inside a single `ThemeExtension` rather than hardcoding visual values inside widget trees.
- **Intentional Motion**: Pair layout changes with subtle 200–300ms spring or ease-out curves and light haptic feedback (`HapticFeedback.selectionClick()`) on primary interactions.
