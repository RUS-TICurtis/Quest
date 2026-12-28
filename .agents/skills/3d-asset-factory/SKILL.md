---
name: 3d-asset-factory
description: Autonomous pipeline for generating cohesive, glossy 3D UI icons and custom 3D emojis from filled base SVGs using headless Blender EEVEE, running strict visual QA, and packing them into sub-2MB WebP sprite sheets + JSON atlases for Flutter.
---

# Autonomous 3D Icon & Emoji Factory Skill

## Purpose
Governs the automated creation, rendering, visual QA, and Flutter integration of custom 3D UI icons and glossy 3D emojis. Enforces locked camera/lighting/material consistency, 8GB RAM safety, and Quest's asset licensing policy (`docs/architecture/emoji_asset_policy.md`).

## Directory Contract
- `tools/asset_factory/raw_svgs/` — Input filled base vectors (MIT/CC0/Apache-2.0/CC-BY-4.0 only).
- `tools/asset_factory/renders/` — Temporary `128x128` RGBA PNG outputs (git-ignored).
- `tools/asset_factory/render_3d_blender.py` — Headless Blender EEVEE batch extruder & renderer.
- `tools/asset_factory/pack_atlas.py` — Strict visual QA gate + WebP sprite sheet & JSON atlas packer.
- `assets/sprites/icons_3d_atlas.webp` & `assets/sprites/icons_3d_atlas.json` — Final packed atlas consumed by Flutter (`CustomPaint` / `drawImageRect`).

## Hard Rules
1. **License Compliance:** Only use **MIT** (`microsoft/fluentui-emoji`, `lucide`, `tabler`), **CC0** (`realvjy/3dicons`), **Apache 2.0** (`tossface`), or **CC BY 4.0** (`googlefonts/noto-emoji`, `twemoji`). **Never** use `CC BY-SA` (e.g., OpenMoji) or proprietary vendor assets (Apple, Samsung, WhatsApp).
2. **Filled SVGs Required:** Stroke-only SVGs (e.g., standard Lucide) must be converted to filled paths (`object-stroke-to-path`) before Blender extrusion, or use filled icon variants.
3. **8GB RAM & CPU Protection:**
   - Always run Blender headlessly: `blender -b -P tools/asset_factory/render_3d_blender.py`.
   - Always use `BLENDER_EEVEE_NEXT` (or `BLENDER_EEVEE`) with `taa_render_samples = 16` — never Cycles CPU raytracing for batch icon sets.
   - Mark shared materials `use_fake_user = True` before calling `bpy.ops.outliner.orphans_purge(...)` after each icon so RAM stays flat (~60–250 MB) without deleting shared materials.
4. **Post-Scale Bevels & 12% Safe-Zone Margin:** Normalize every imported SVG to `1.72` units inside a `2.0 × 2.0` orthographic frame (`14%` margin) and compute `extrude` / `bevel_depth` in normalized space so small `24×24` SVGs never explode.
5. **Strict Visual QA Gate:** Every PNG must pass `pack_atlas.py` (non-empty alpha AND zero opaque pixels touching the 1px outer border) before entering the `.webp` atlas.
6. **Zero Heavy Runtime Dependencies:** Flutter consumes only the final `.webp` + `.json` atlas — never bundle raw SVGs or `.blend` files.
