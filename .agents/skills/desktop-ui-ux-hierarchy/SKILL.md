---
name: desktop-ui-ux-hierarchy
description: Enforces desktop-grade layout hierarchies, multi-pane split architectures, pointer/hover affordances, keyboard shortcuts, compact typography scaling, and window responsiveness across Flutter and any desktop UI framework.
---

# Desktop UI/UX Architecture & Hierarchy Skill

## Purpose
Desktop applications fail when they are merely stretched mobile apps. This skill enforces authentic desktop ergonomics—multi-pane information density, pointer-first interactions, keyboard navigation, compact vertical rhythm, and native windowing—modeled after **Telegram Desktop**, **WhatsApp Desktop**, **Slack**, and **macOS/Windows HIG**. It applies universally across frameworks and provides concrete enforcement rules for **Flutter (Windows, macOS, Linux, Web)**.

---

## 1. Responsive Breakpoints & Multi-Pane Architecture

Never render a single-column mobile list stretched across a `1440px` monitor. Transition fluidly across three layout tiers based on viewport width:

| Tier | Viewport Width | Pane Architecture | Navigation Pattern |
| :--- | :--- | :--- | :--- |
| **Compact (Mobile / Narrow Split)** | `< 680px` | **1-Pane:** Full-width list OR full-width detail view. | Bottom navigation bar (`56dp`) + push/pop route transitions. |
| **Medium (Tablet / Half-Screen)** | `680px – 1099px` | **2-Pane Master-Detail:** Left list (`300px–340px` fixed) + Right flexible workspace (`1fr`). | Compact Navigation Rail (`64px–72px`) or top folder tabs inside the Master pane. |
| **Expanded (Full Desktop)** | `≥ 1100px` | **3-Pane Workspace:**<br>1. **Nav Rail** (`68px` fixed)<br>2. **Master List** (`320px–380px`, user-resizable via drag handle)<br>3. **Active Stage** (`1fr` flexible) + optional **Right Inspector Drawer** (`320px–360px` collapsible for Shared Media / Profile Info). | Persistent left icon rail (`Chats`, `Updates/Stories`, `Calls`, `Archived`, `Settings`) + instant zero-animation pane switching. |

### Critical Layout Rules
1. **Constrained Reading Line Length:** Inside wide chat stages or feed columns, cap text/bubble maximum width at **`600px–680px`** (or `65%` of the stage width) so lines stay between 60–80 characters and never stretch across an ultrawide monitor.
2. **Draggable Pane Splitters:** Separate the Master List and Active Stage with a `1px` hairline divider (`rgba(128,128,128,0.16)`) wrapped in a `6px` hit-area `MouseRegion` (`SystemMouseCursors.resizeColumn`) so users can resize the chat list between `280px` and `460px`.
3. **Zero Push-Navigation for List Selection:** Clicking a chat or item on desktop MUST swap the Active Stage content **in-place immediately** without slide-in mobile page transitions.

---

## 2. Desktop Sizing, Density & Spacing Scale

Desktop users sit closer to high-DPI displays with precise cursors (`1px` accuracy vs. `48dp` fingertips). Tighten vertical padding by **15–25%** compared to mobile while keeping horizontal breathing room generous:

| Component | Mobile Size | Desktop Size | Desktop Notes |
| :--- | :--- | :--- | :--- |
| **List Row Height (Chat / Feed)** | `72dp–76dp` | **`60px–64px`** | Compact 2-line density; shows 12–15 chats at once without scrolling. |
| **List Avatar Diameter** | `52dp–56dp` | **`44px–46px`** | Header avatars = `36px`; inline reply thumbnails = `40px`. |
| **Top Pane Header Height** | `56dp–64dp` | **`52px–56px`** | Aligned horizontally across Master Pane and Active Stage for a continuous top hairline. |
| **Primary Button Height** | `48dp` | **`34px–38px`** | Border radius `8px–10px` (crisp rounded rectangles rather than oversized mobile pills). |
| **Text Input / Composer** | `48dp` min | **`38px–42px`** base | Auto-expands vertically up to `160px` max height (`~6 lines`), then scrolls internally. |
| **Icon Size (Toolbar / Rail)** | `24dp` | **`20px–22px`** | `1.75px` stroke weight for crisp 1x/2x monitor rendering. |
| **Base Spacing Grid** | `4dp / 8dp` | **`4px / 8px`** | Outer window padding `12px–16px`; inter-element gap `8px–12px`. |

---

## 3. Desktop Typography Adjustments

Pair with the **Social Typography Hierarchy** skill, applying desktop optical adjustments:
* **Base Body Size:** `14px`–`14.5px` (desktop screens sit ~50–70 cm from the eye, making `14px` optically equivalent to `15px–16px` on mobile).
* **Line Height:** Slightly tighter than mobile (`1.32`–`1.40` for chat messages; `1.20` for list titles).
* **Selectable Text by Default:** Unlike mobile (where long-press opens a bubble menu), chat messages and post captions on desktop MUST support native mouse drag text selection (`SelectableText` / `SelectionArea`) without hijacking pointer drag gestures.

---

## 4. Pointer, Hover & Right-Click Ergonomics (Replacing Touch Gestures)

Mobile gestures (`swipe-to-reply`, `long-press-to-peek`, `pull-to-refresh`) do not exist on trackpads/mice. Every touch interaction MUST have a deterministic pointer equivalent:

1. **Hover State Feedback (`120ms` ease-out):**
   * Every clickable row, button, and icon MUST show a subtle surface tint on hover (`rgba(0,0,0,0.04)` light / `rgba(255,255,255,0.06)` dark) and set `SystemMouseCursors.click` on interactive triggers.
2. **Hover-Reveal Inline Actions (Replacing Swipe Actions):**
   * **On Chat List Rows:** Hovering reveals a subtle downward chevron (`⌄`) or quick-mute/pin icon on the right edge without shifting layout geometry.
   * **On Message Bubbles:** Hovering reveals a compact floating action pill (`Reply`, `React 😊`, `Forward`) anchored beside the bubble—replacing mobile's swipe-to-reply gesture.
3. **Native Context Menus (Right-Click / Secondary Click):**
   * Right-clicking any chat row, message bubble, avatar, or media item MUST open a crisp, compact context menu (`minWidth: 180px`, `borderRadius: 10px`, `itemHeight: 34px`) positioned at the cursor (`onSecondaryTapDown`) with keyboard shortcut hints right-aligned in tertiary ink (e.g., `Reply      Ctrl+R`, `Delete     Del`).
4. **Media & Story Viewer Controls on Desktop:**
   * Instead of invisible screen-edge tap zones, render explicit translucent circular **Previous (`‹`)** and **Next (`›`)** arrow buttons flanking the centered vertical story card (`9:16` frame centered over a blurred dark backdrop), plus a visible **Pause/Play** toggle and **Mute/Unmute** button in the top header.

---

## 5. Mandatory Keyboard Shortcuts & Focus Management

A desktop app is unusable without keyboard-first navigation. Implement global `Shortcuts` + `Actions` (or `CallbackShortcuts`):

* **`Enter`:** Send message in composer.
* **`Shift + Enter`:** Insert newline in composer.
* **`Esc`:** Close active modal/story viewer → Cancel active reply/edit → Clear search query → Deselect active chat (returning Active Stage to empty placeholder).
* **`Ctrl/Cmd + K` (or `Ctrl/Cmd + F`):** Focus global chat search input immediately.
* **`Alt + Up / Down` (or `Ctrl + Tab` / `Ctrl + Shift + Tab`):** Cycle to previous/next conversation in the Master List.
* **`Up Arrow` (when composer is empty):** Quick-edit your last sent message (Telegram/Slack standard).
* **`Left / Right Arrow` & `Spacebar` (in Story/Media Viewer):** Previous segment, Next segment, and Pause/Resume playback.
* **Visible Focus Rings:** Maintain a `2px` high-contrast focus outline when navigating via `Tab`, while suppressing focus rings on pure mouse clicks.

---

## 6. Window Chrome, Scrollbars & Modals

1. **Custom / Integrated Title Bar:**
   * Leave top-left (`76px` on macOS for traffic lights) or top-right (`138px` on Windows for minimize/maximize/close) clear when extending content into the title bar (`DragToMoveArea`), so users can drag the window from any empty header space.
2. **Desktop Scrollbars:**
   * Always render a thin, hover-expanding scrollbar (`6px` idle -> `8px` hovered, `Radius.circular(4)`) on scrollable lists and chat histories—never hide scrollbars on desktop.
3. **Modals & Dialogs:**
   * Never stretch dialogs full-screen on desktop. Constrain confirmation prompts (like *"Delete chat?"*) to **`360px–420px` max width**, centered with a subtle elevation shadow and `14px–16px` corner radius.
   * For multi-item pickers (Emoji/Sticker/GIF picker), render a **floating popover (`340px × 420px`)** anchored directly above the composer's emoji button rather than a bottom sheet.

---

## 7. Flutter Desktop Enforcement Implementation

Use this adaptive layout shell and desktop interaction wrapper across all screens:

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum AppLayoutTier { compact, medium, expanded }

class DesktopLayoutSpec {
  final AppLayoutTier tier;
  final double masterWidth;
  final double railWidth;
  final double maxBubbleWidth;

  const DesktopLayoutSpec({
    required this.tier,
    required this.masterWidth,
    required this.railWidth,
    required this.maxBubbleWidth,
  });

  factory DesktopLayoutSpec.fromWidth(double width, {double customMasterWidth = 340}) {
    if (width < 680) {
      return DesktopLayoutSpec(
        tier: AppLayoutTier.compact,
        masterWidth: width,
        railWidth: 0,
        maxBubbleWidth: width * 0.80,
      );
    } else if (width < 1100) {
      return DesktopLayoutSpec(
        tier: AppLayoutTier.medium,
        masterWidth: customMasterWidth.clamp(280, 380),
        railWidth: 68,
        maxBubbleWidth: 560,
      );
    } else {
      return DesktopLayoutSpec(
        tier: AppLayoutTier.expanded,
        masterWidth: customMasterWidth.clamp(300, 440),
        railWidth: 68,
        maxBubbleWidth: 640,
      );
    }
  }

  bool get isDesktopOrTablet => tier != AppLayoutTier.compact;
}

/// Reusable desktop hover wrapper with cursor & subtle surface highlight
class DesktopHoverTile extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final void Function(TapDownDetails details)? onSecondaryTapDown;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;

  const DesktopHoverTile({
    super.key,
    required this.child,
    this.onTap,
    this.onSecondaryTapDown,
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
    this.padding = EdgeInsets.zero,
  });
  @override
  State createState() => _DesktopHoverTileState();
}

class _DesktopHoverTileState extends State {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hoverColor = isDark
      ? Colors.white.withValues(alpha: 0.06)
      : Colors.black.withValues(alpha: 0.04);
    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => hovered = true),
      onExit: () => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapDown: widget.onSecondaryTapDown,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: widget.padding,
          decoration: BoxDecoration(
            color: _hovered ? hoverColor : Colors.transparent,
            borderRadius: widget.borderRadius,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
```

Mandatory Agent Checklist Before Writing Desktop / Cross-Platform UI

1. **No Stretched Mobile Screens:** Any list or detail view must adapt via LayoutBuilder / DesktopLayoutSpec into a multi-pane layout above 680px.
2. **Hover + Right-Click Parity:** Every swipe or long-press action on mobile MUST have a hover-revealed button or onSecondaryTapDown context menu on desktop.
3. **Keyboard-First Composer & Navigation:** Enter sends, Shift+Enter breaks lines, Esc dismisses overlays/selection, and Ctrl/Cmd+K focuses search.
4. **Anchored Popovers Over Full-Width Bottom Sheets:** Above 680px, render pickers (emoji/stickers/attachments) as anchored popovers (~340x420px) and confirmations as centered ~400px dialogs.
5. **Selectable Text:** Chat message bodies and post text must support mouse drag text selection on desktop.