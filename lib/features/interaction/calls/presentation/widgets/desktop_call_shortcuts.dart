import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Focus-safe desktop call keyboard shortcut resolver following Telegram Desktop
/// conventions:
/// - Never hijacks bare letter keys or Enter while an [EditableText] is focused.
/// - `Esc` during an active call minimizes to floating PiP (never abruptly hangs up).
/// - `Ctrl/Cmd + Shift + M` (or bare `M` when unfocused): Toggle Mute
/// - `Ctrl/Cmd + Shift + V` (or bare `V` when unfocused): Toggle Video
/// - `Ctrl/Cmd + Shift + S`: Toggle Screen Share
/// - `Ctrl/Cmd + Shift + E`: End Call
enum DesktopCallShortcutAction {
  toggleMute,
  toggleVideo,
  toggleScreenShare,
  minimize,
  endCall,
  answerIncoming,
  declineIncoming,
  silenceIncoming,
}

class DesktopCallShortcuts {
  const DesktopCallShortcuts._();

  static bool isTextInputFocused() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    if (focusContext.widget is EditableText) return true;
    return focusContext.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  static DesktopCallShortcutAction? resolveActiveCallKey(
    KeyEvent event, {
    bool? textInputFocusedOverride,
  }) {
    if (event is! KeyDownEvent) return null;
    final key = event.logicalKey;
    final kb = HardwareKeyboard.instance;
    final isPrimaryMod = kb.isControlPressed || kb.isMetaPressed;
    final isShift = kb.isShiftPressed;
    final hasTextFocus = textInputFocusedOverride ?? isTextInputFocused();

    if (isPrimaryMod && isShift) {
      if (key == LogicalKeyboardKey.keyM) {
        return DesktopCallShortcutAction.toggleMute;
      }
      if (key == LogicalKeyboardKey.keyV) {
        return DesktopCallShortcutAction.toggleVideo;
      }
      if (key == LogicalKeyboardKey.keyS) {
        return DesktopCallShortcutAction.toggleScreenShare;
      }
      if (key == LogicalKeyboardKey.keyE) {
        return DesktopCallShortcutAction.endCall;
      }
    }

    if (hasTextFocus) return null;

    if (key == LogicalKeyboardKey.escape) {
      return DesktopCallShortcutAction.minimize;
    }
    if (!isPrimaryMod && !kb.isAltPressed) {
      if (key == LogicalKeyboardKey.keyM) {
        return DesktopCallShortcutAction.toggleMute;
      }
      if (key == LogicalKeyboardKey.keyV) {
        return DesktopCallShortcutAction.toggleVideo;
      }
    }
    return null;
  }

  static DesktopCallShortcutAction? resolveIncomingCallKey(
    KeyEvent event, {
    bool? textInputFocusedOverride,
  }) {
    if (event is! KeyDownEvent) return null;
    final hasTextFocus = textInputFocusedOverride ?? isTextInputFocused();
    if (hasTextFocus) return null;

    final key = event.logicalKey;
    final kb = HardwareKeyboard.instance;
    if (kb.isControlPressed || kb.isMetaPressed || kb.isAltPressed) return null;

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return DesktopCallShortcutAction.answerIncoming;
    }
    if (key == LogicalKeyboardKey.escape) {
      return DesktopCallShortcutAction.declineIncoming;
    }
    if (key == LogicalKeyboardKey.keyM) {
      return DesktopCallShortcutAction.silenceIncoming;
    }
    return null;
  }
}
