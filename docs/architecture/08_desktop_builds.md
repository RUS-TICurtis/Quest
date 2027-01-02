# Desktop (Windows) Build Architecture & Packaging Guide

_Last Modified: 2027-01-02_

This document specifies the Windows desktop configuration, build script, and packaging pipeline for Quest. Desktop ships strictly as a single standalone **`prod`** flavor (`Quest.exe`, MSIX `identity_name: com.quest.quest`).

---

## 1. Overview & Architecture

Quest supports native Windows compilation (`windows/`) alongside Android and iOS. The Windows build outputs a high-performance release binary and associated assets, with optional MSIX modern packaging for Windows 10/11 installation.

### Platform Adaptations
Mobile-only hardware features and services are conditionally guarded to ensure safe desktop runtime:
- **Global Scroll & Windowing (`QuestScrollBehavior`, `app.dart`, `windows/runner/win32_window.cpp`)**: Enables `PointerDeviceKind.mouse` drag scrolling across all `PageView`s, horizontal carousels, and draggable sheets, and clamps Win32 minimum window dimensions (`420 × 640` DPI-scaled via `WM_GETMINMAXINFO`).
- **Authentication (`AuthRepository` & `desktop_oauth_server.dart`)**: Uses a deterministic local loopback HTTP callback server (`127.0.0.1:43821–43825` with ephemeral fallback) with `HtmlEscape` error rendering.
- **Camera & Media Guards (`ContainerAvatarPicker`, `ChatMediaActions`, `WhatsAppTextField`, `MediaEditPreviewScreen`, `HybridAttachmentSheet`)**: Guards `ImageSource.camera` calls on desktop to avoid `image_picker_windows` `cameraDelegate` crashes, hides no-op desktop Crop/HD controls, supports mouse-wheel scale & `Shift+Wheel` rotation on `DraggableMediaOverlay`, and wires `FilePicker` selection into `HybridAttachmentSheet` so `HD`, `Spoiler`, `View Once`, and captions work on desktop.
- **Feed, Stories & Navigation (`VideoFeed`, `StoryViewerModalV2`, `StoryDesktopControls`, `StoryGestureWrapper`, `StoryCreatorScreen`, `FeedVideoPool`, `StoryStreamVideoPlayer`)**: Adds mouse-wheel paging and keyboard shortcuts (`ArrowUp`/`ArrowDown`/`Space`/`M`) to `VideoFeed`; adds desktop `<`/`>` paddles and keyboard shortcuts (`ArrowLeft`/`ArrowRight`/`Space`/`Esc`) to `StoryViewerModalV2`; constrains `StoryCreatorScreen` preview to `420px`; treats Windows VPN/WSL/Hyper-V virtual adapters as unmetered unless `ConnectivityResult.mobile` is reported.
- **Chats, Comments, Communities, Radar, Games & Stage (`MessagesScreen`, `CommentComposerBar`, `CommunitiesScreen`, `RadarScreen`, `TicTacToeScreen`, `TruthOrDareScreen`, `QuestStageAudioService`)**: Clears deleted threads in the `>= 860px` split pane and opens `Cortex AI` in-pane; handles `Enter` send vs `Shift+Enter` newline in `CommentComposerBar`; uses responsive `SliverGridDelegateWithMaxCrossAxisExtent(300)` for Communities; hides unlocated desktop Accra self-pin and prompts Windows Location Settings on `RadarScreen`; caps mini-game widths with `LayoutBuilder` glyph scaling; catches desktop mic publish errors in `QuestStageAudioService` without reconnect loops.
- **Local Notifications (`AppNotificationService`)**: Bypasses Android/Darwin notification channel initialization on Windows.
- **Media Compression (`MediaCompressor`)**: Bypasses mobile-only `v_video_compressor` / `flutter_image_compress` on Windows and uploads directly.

---

## 2. Configuration (`pubspec.yaml`)

Desktop MSIX packaging is configured via the `msix` package:

```yaml
dev_dependencies:
  msix: ^3.18.0

msix_config:
  display_name: Quest
  publisher_display_name: RUS-TICurtis
  identity_name: com.quest.quest
  publisher: CN=RUS-TICurtis
  msix_version: 1.0.0.0
  logo_path: windows/runner/resources/app_icon.ico
  capabilities: internetClient, privateNetworkClientServer
  languages: en-US
```

---

## 3. Build & Packaging Script (`build_windows.ps1`)

The release pipeline is automated through `build_windows.ps1`.

### Usage
```powershell
# Standard Portable Release Build + Zip
.\build_windows.ps1

# Portable Release + Sideloadable / Certified MSIX Package
.\build_windows.ps1 -CreateMsix

# Skip code analysis
.\build_windows.ps1 -SkipAnalyze
```

### Pipeline Stages
1. **Prod-Only Enforcement**: Always passes `--dart-define=FLAVOR=prod` and defaults to `Release` (`-DebugBuild` is blocked from `.exe`/`.msi`/`.msix` packaging to prevent shipping non-redistributable Debug CRT DLLs). Inno Setup defaults to per-user `{localappdata}\Programs\Quest` (`PrivilegesRequired=lowest`).
2. **Verification (`flutter analyze`)**: Ensures zero errors and zero warnings before compilation.
3. **Flutter Windows Release Build (`flutter build windows --release --dart-define=FLAVOR=prod`)**: Compiles native C++ runner, Flutter engine, and Dart AOT snapshots into `build\windows\x64\runner\Release\`.
4. **Portable Distribution Directory & Archive**: Copies runtime binaries (`Quest.exe`), strips `.pdb` symbols, and generates portable `.zip` plus optional Inno Setup `.exe`, WiX `.msi`, or signed `.msix` installers in `build\windows_dist\`.

---

## 4. Firebase C++ SDK Offline Backup & Build Cleanup
- **Local Backup Archive (`917.5 MB`)**: `C:\Users\Curtis\Documents\_Github\secrets\quest\firebase_cpp_sdk_windows_13.11.0.zip`
- **Automatic Restore**: `build_windows.ps1` checks for `build\windows\x64\firebase_cpp_sdk_windows_13.11.0.zip` and `build\windows\x64\extracted\firebase_cpp_sdk_windows\`. If both are absent (for example after running `flutter clean`), `build_windows.ps1` automatically copies the backup archive into `build\windows\x64\` so CMake extracts it locally without re-downloading.
- **Manual Restore Command** (if running raw `flutter build windows` after `flutter clean`):
  ```powershell
  New-Item -ItemType Directory -Path "build\windows\x64" -Force | Out-Null
  Copy-Item "C:\Users\Curtis\Documents\_Github\secrets\quest\firebase_cpp_sdk_windows_13.11.0.zip" "build\windows\x64\" -Force
  ```
