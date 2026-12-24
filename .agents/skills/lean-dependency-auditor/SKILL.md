---
name: lean-dependency-auditor
description: Evaluates whether a requirement should be implemented with native SDK code, existing packages, or a new dependency, preventing package bloat, native binary overhead, and maintenance risk.
---

# Lean Dependency & Build-vs-Install Auditor

Whenever a feature might tempt an agent to reach for a third-party package, run this audit before touching `pubspec.yaml` or any dependency manifest.

---

## 1. Automatic "Do Not Install" Categories (Write a Modular Helper Instead)

Implement these directly inside `lib/core/utils/` or `lib/core/widgets/` (keeping files `<= 650` lines) instead of adding packages:

| Common Temptation | Native / Few-Lines Alternative |
| :--- | :--- |
| **Simple Glassmorphism / Blur Cards** | Built-in `ClipPath` (`ContinuousRectangleBorder`) + `BackdropFilter` + `Container` linear border gradient (`~35` lines). |
| **Debounce / Throttle / Rate Limit** | Simple `Timer`-based `Debouncer` / `Throttler` class (`~20` lines). |
| **Validators, Formatters & Time-Ago** | Dart extensions on `String` and `DateTime` (`~30–50` lines). |
| **UUIDs / Random Tokens** | `dart:math` `Random.secure()` hex/v4 generator (`~15` lines) or existing `uuid` transitive dep if already locked. |
| **Simple HTTP / REST Calls** | Existing HTTP client (`dio` / `http` / `dart:io`)—never mix two HTTP libraries in one project. |
| **Basic Shimmer / Pulse / Fade Effects** | Built-in `AnimationController` + `LinearGradient` `ShaderMask` or `AnimatedOpacity` (`~40` lines). |
| **Simple State / Event Bus** | Existing Riverpod `Notifier` / `StreamController`—never add `event_bus`, `get_it`, or secondary state packages. |
| **Basic Responsive Breakpoints** | `LayoutBuilder` or `MediaQuery.sizeOf(context)` extension (`~15` lines). |

---

## 2. When a Third-Party Package *Is* Justified

Approve proposing a package **only** when the problem involves high-risk, platform-heavy, or standards-complex engineering:
- **Cryptography, TLS, & Secure Enclave Storage** (`flutter_secure_storage`, `cryptography`).
- **Low-Level SQLite / Native FFI Engines** (`drift`, `sqlite3_flutter_libs`).
- **Hardware Codecs, WebRTC, Camera, & OS Push Bridges** (`firebase_messaging`, `flutter_local_notifications`, `livekit_client`).
- **Complex Grapheme / Emoji / Rich Text Parsing** (`characters`, when native UTF-16 `String` indexing breaks multi-codepoint emojis).

---

## 3. Pre-Install Audit Checklist (Required Before Asking User)

If a package passes Section 2, verify these 4 checks before requesting permission:
1. **Duplicate Check:** Confirm no already-installed package in `pubspec.yaml` provides overlapping functionality.
2. **APK / IPA Size Impact:** Flag any native `.so` / `.xcframework` binaries or bundled assets added to the release build.
3. **Maintenance & Null-Safety Health:** Confirm active maintenance, Dart 3 compatibility, and low transitive dependency count.
4. **8GB RAM / Codegen Impact:** Note whether the package requires `build_runner` code generation.

---

## 4. Required User Proposal Format

Present the decision concisely in **4 lines** before installing anything:
- **DIY Option (~X lines):** What a custom file in `lib/core/` looks like and its limits.
- **Package Option (`<package_name>`):** Why it's needed and its approximate app-size/dependency footprint.
- **Recommendation:** Pick the leaner option clearly.
- **Action:** Ask `"Install <package_name> or build the custom helper?"`
