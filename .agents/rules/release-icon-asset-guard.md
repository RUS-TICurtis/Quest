---
trigger: always_on
description: Prevents missing icons and broken Lottie/bundled assets in Flutter release builds by enforcing statically analyzable const IconData constants, explicit pubspec asset declarations, and release tree-shake safeguards.
---

# Release Icon & Asset Integrity Guard

Whenever adding or editing navigation icons, custom icon fonts (`phosphor_flutter`, `lucide_icons_flutter`, `cupertino_icons`), or bundled assets (Lottie `.tgs`/`.json`, sprites, logos) in Flutter:

1. **Statically Analyzable `const IconData` Only:** Always reference icon glyphs via compile-time `const` constants (e.g., `static const IconData _homeIcon = PhosphorIconsRegular.house;`, `CupertinoIcons.compass`, `LucideIcons.search`). Never construct `IconData(...)` dynamically at runtime or pass non-constant icon lookups that Flutter's release `--tree-shake-icons` pass can strip.
2. **Keep `--tree-shake-icons` Enabled:** Do **not** add `--no-tree-shake-icons` to release build scripts (`build_android.ps1`, `build_apk.ps1`, `build_windows.ps1`)—disabling tree-shaking bloats release binaries by ~8 MB of unused font glyphs. Fix missing release icons at the root cause by making every `IconData` reference compile-time `const`.
3. **Explicit `pubspec.yaml` Asset Declarations:** Every directory containing Lottie (`.tgs`/`.json`), sprite atlases, or branding images MUST be declared explicitly in `pubspec.yaml` (Flutter does not recursively bundle undeclared subdirectories).
4. **Clean Asset Manifests on Asset Changes:** Whenever `pubspec.yaml` assets or icon packages change, ensure `flutter pub get` runs (do not rely on stale `--no-pub` caches) before cutting a release build.
5. **Load Full Skill:** Load `.agents/skills/release-icon-asset-guard/SKILL.md` when diagnosing release-only missing icons or broken Lottie/asset rendering.
