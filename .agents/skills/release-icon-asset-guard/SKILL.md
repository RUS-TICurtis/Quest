---
name: release-icon-asset-guard
description: Prevents and diagnoses release-only missing icons and broken Lottie/bundled assets in Flutter by enforcing statically analyzable const IconData constants, explicit pubspec.yaml asset directories, and safe release build flags.
---

# Release Icon & Asset Integrity Guard

## When to Use
- Adding or swapping navigation/UI icon packs (`phosphor_flutter`, `cupertino_icons`, `lucide_icons_flutter`).
- Adding or debugging Lottie (`.tgs` / `.json`), sprite atlases, or branding assets that work in `debug`/`dev` but break in `release`.
- Updating `build_android.ps1`, `build_apk.ps1`, or `build_windows.ps1`.

## Core Checklist
1. **Static `const IconData` Constants:**
   - Declare nav and reusable icons as `static const IconData` (e.g., `PhosphorIconsRegular.house`, `PhosphorIconsFill.house`, `CupertinoIcons.compass`).
   - Avoid runtime `IconData(codePoint, ...)` or non-const factory helpers when `--tree-shake-icons` is active.
2. **Keep Release Tree-Shaking Enabled:**
   - Never pass `--no-tree-shake-icons` in release build scripts (it bundles ~8 MB of unused glyphs across `lucide_icons_flutter`, `phosphor_flutter`, `MaterialIcons`, and `cupertino_icons`). Instead, ensure every `IconData` is a compile-time `const` so Flutter's tree-shaker preserves used glyphs automatically.
3. **Lottie & Bundled Assets:**
   - Confirm every exact asset directory (e.g., `assets/emojis/lottie/`, `assets/branding/`) is listed under `flutter: assets:` in `pubspec.yaml`.
   - After modifying `pubspec.yaml` assets or adding an icon font package, run `flutter pub get` (or a clean build) so the release `AssetManifest` and `FontManifest` are regenerated.
