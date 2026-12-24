# Enforce Satin Glassmorphic UI/UX Aesthetic

**CRITICAL INSTRUCTION FOR ALL AGENTS:**
Whenever designing or building a new screen, feature module, or major UI component in this repository, you **MUST** follow `.agents/skills/flutter-ui-ux-aesthetic/SKILL.md`:

1. **Satin / Warm Glassmorphic Baseline**: Anchor glass surfaces in warm whites/alabaster (`#FAF9F6`, `#FFFFFF` at 75%–88% opacity), soft blur (`sigma: 8–14`), 1px specular top-left highlight borders, `ContinuousRectangleBorder` squircles, and 4.5:1+ text contrast.
2. **GPU & Frame-Rate Safety**: Use real `BackdropFilter` only on stationary chrome (floating navbars, modal sheets, pinned headers). Use lightweight translucent gradient containers ("Faux-Glass") inside scrollable `ListView` / `GridView` items.
3. **Mandatory Variation Prompt**: Unless the user has already specified an aesthetic mode, ask the user which of the 5 complementary modes to blend with the Satin Glass baseline:
   - `1` **Tactile Bento Grid** (dashboards, profiles, settings)
   - `2` **Soft Tactile Depth** (media players, toggles, interactive controls)
   - `3` **Organic Editorial** (onboarding, feeds, stories, discovery)
   - `4` **Spatial Layered Depth** (creation flows, drawers, multi-step actions)
   - `5` **Atmospheric Ambient Glow** (hero cards, live states, empty/celebration screens)
4. **Tokenized & Tactile**: Keep blur sigmas, opacities, shadow pairs, and border gradients in a `ThemeExtension` (never hardcoded in widget trees), and pair layout transitions with 200–300ms spring/ease-out curves and `HapticFeedback.selectionClick()`.
