_Last Modified: 2026-08-07_

## 2. Technology Stack & Dependencies

| Layer | Technology | Version | Purpose |
| :--- | :--- | :--- | :--- |
| **Framework** | Flutter SDK | `^3.12.0` | Cross-platform UI toolkit targeting all 6 major platforms |
| **Language** | Dart | `>=3.0.0` | Strongly-typed client logic |
| **State Management** | `flutter_riverpod` | `^3.4.2` | Compile-safe, reactive state notifiers & dependency injection |
| **Routing** | `go_router` | `^17.3.0` | Declarative, URL-aware routing with shell navigation & deep links |
| **Local Database** | `isar` & `isar_flutter_libs` | `^3.1.0+1` | High-performance embedded NoSQL database for offline sync |
| **Cloud Backend** | `supabase_flutter` | `^2.16.0` | Auth, Postgres DB, real-time channels, edge functions, storage |
| **Typography** | `google_fonts` (Inter) | `^8.2.0` | Consistent, readable modern sans-serif typography |
| **Vector & Images** | `flutter_svg`, `cached_network_image` | `^2.3.0`, `^3.4.1` | Crisp SVGs and cached CDN media rendering |
| **Visual Effects** | `shimmer`, `intl` | `^3.0.0`, `^0.20.3` | Polished skeleton loading & localized formatting |
| **Build System** | Custom PS1 scripts | `N/A` | Two-flavor build system: `dev` (debug-only) and `main` (debug/release); updated `build_apk.ps1`, `build_android.ps1`, `build_install_arm64.ps1`, and `android/app/build.gradle.kts` |
| **Emojis & Parsing** | `emoji_extension` | `^1.3.0` | Parsing Unicode 17.0 emojis, shortcodes, and modifiers |

---
