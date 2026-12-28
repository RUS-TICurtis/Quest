_Last Modified: 2026-12-28_

# 8. Platform Notes

## Android

| Property | Value |
|---|---|
| Flavors (`dimension = "app"`) | `prod` (`com.quest.quest`, `Quest`, `io.supabase.quest`, `quest`) · `dev` (`com.quest.quest.dev`, `Quest Dev`, `io.supabase.quest.dev`, `quest-dev`) |
| Min SDK | Flutter Min SDK |
| Target SDK | Flutter Target SDK |
| Build System | Gradle (Kotlin DSL) |
| Native Arch | `arm64-v8a`, `armeabi-v7a`, `x86_64` (Split APKs available) |

**Notes:**
- `android.permission.INTERNET` and `android.permission.ACCESS_NETWORK_STATE` in `android/app/src/main/AndroidManifest.xml` ensure release APK builds have full network connectivity for Supabase and Google Auth.
- Flavor-parameterized deep links (`${authScheme}://login-callback` and `${launchScheme}://launch`) prevent side-by-side OAuth and Home Widget collisions between `Quest` (`prod`) and `Quest Dev` (`dev`).
- `<queries>` declares `https`, `mailto`, `tel`, and `PROCESS_TEXT` for Android 11+ `url_launcher` package visibility.
- **Bi-Directional Android Share Sheet**: `AndroidManifest.xml` declares three `<activity-alias>` targets (`.ShareToChatAlias`, `.ShareToStoryAlias`, `.ShareToPostAlias`) plus `androidx.core.content.FileProvider` (`res/xml/file_paths.xml`) and Direct Share shortcuts (`res/xml/shortcuts.xml`), bridged via `ShareBridgeHandler.kt` (`com.quest.quest/share_methods`, `com.quest.quest/share_inbound_stream`) with 50 MB/file and 10-file inbound caps and `FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY` replay protection.
- `android/app/proguard-rules.pro` keeps LiveKit/WebRTC JNI classes (`org.webrtc.**`, `io.livekit.**`, `com.cloudwebrtc.webrtc.**`) for Release R8 builds.
- `Env.flavor` / `Env.isDev` loads `.env.dev` (falling back to `.env`) when built with `--dart-define=FLAVOR=dev`.
- Google Sign-In Android OAuth Client IDs are registered in Google Cloud Console (`quest-845a8`) for both flavors:
  - **Prod (`com.quest.quest`)**: `996278496397-77me1768c7aqaokg9ckldbqvcrt4dh18.apps.googleusercontent.com`
  - **Dev (`com.quest.quest.dev`)**: `996278496397-mmh01rcng7qes2jtjqcn8bp43g9ugvoo.apps.googleusercontent.com`
  - **Web / Supabase**: `996278496397-o0gap7h710fhhea5lpuej20rtepfnire.apps.googleusercontent.com`

## iOS

| Property | Value |
|---|---|
| Bundle ID | `com.example.quest` |
| CFBundleName | `Quest` |
| Deployment Target | iOS 13.0 |
| Supported Architectures | `arm64` (device), `x86_64` (simulator) |

**Notes:**
- `ios/Runner/Info.plist` declares `CFBundleURLTypes` (`io.supabase.quest`, `io.supabase.quest.dev`, `quest`, `quest-dev`), `LSApplicationQueriesSchemes` (`https`, `http`, `mailto`, `tel`), and `NSBluetoothAlwaysUsageDescription` for WebRTC/LiveKit Bluetooth audio routing.
- `google_fonts` requires internet access on first launch for font download; subsequent loads use cache

## Web

| Property | Value |
|---|---|
| Primary URL / URI | `https://questrun-one.vercel.app` |
| Renderer | CanvasKit (default for production) |
| Index | `web/index.html` |

**Notes:**
- Production web host and default Edge Function CORS origin (`supabase/functions/_shared/cors.ts`) is `https://questrun-one.vercel.app`.
- `connectivity_plus` on Web uses `navigator.onLine` — not all network state events are available
- GoRouter handles browser history and deep links natively via `GoRouter.router`

## Desktop (Windows / macOS / Linux)

- Standalone **`prod`** flavor only (`--dart-define=FLAVOR=prod`; no `dev` desktop packaging)
- `QuestScrollBehavior` enables mouse-drag scrolling globally (`lib/core/theme/quest_scroll_behavior.dart`)
- Win32 runner enforces `420 × 640` DPI-scaled minimum window size (`WM_GETMINMAXINFO`)
- Navigation uses `NavigationRail` sidebar (responsive breakpoint: `> 600px` width) and `>= 860px` split-pane chats
- `HapticFeedback` is a no-op on desktop — this is expected
- `url_launcher` must be enabled in the platform runner on macOS (`macos/Runner/DebugProfile.entitlements`)
