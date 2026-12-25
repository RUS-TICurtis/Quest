import 'dart:async';

import 'package:flutter/material.dart';

/// Unified WhatsApp/Instagram Story gesture & lifecycle state machine:
/// - Auto-pauses when the app backgrounds or locks via [WidgetsBindingObserver].
/// - Tap Left (< 28% width) -> [onPrevious]; Tap Right (>= 28%) -> [onNext].
/// - Long Press -> pauses immediately and fades [overlayChrome] after 250ms
///   for clean viewing, restoring on release.
/// - Live vertical drag translation: drag down (> 120px or velocity > 700)
///   dismisses; swipe up (< -80px or velocity < -700) opens reply drawer while
///   keeping playback paused.
class StoryGestureWrapper extends StatefulWidget {
  final Widget child;
  final Widget overlayChrome;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onDismiss;
  final VoidCallback onSwipeUpReply;
  final ValueChanged<bool>? onChromeHiddenChanged;

  const StoryGestureWrapper({
    super.key,
    required this.child,
    required this.overlayChrome,
    required this.onNext,
    required this.onPrevious,
    required this.onPause,
    required this.onResume,
    required this.onDismiss,
    required this.onSwipeUpReply,
    this.onChromeHiddenChanged,
  });

  @override
  State<StoryGestureWrapper> createState() => _StoryGestureWrapperState();
}

class _StoryGestureWrapperState extends State<StoryGestureWrapper>
    with WidgetsBindingObserver {
  bool _isLongPressing = false;
  bool _hideChrome = false;
  double _dragOffsetY = 0.0;
  Timer? _chromeHideTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _chromeHideTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      widget.onPause();
    } else if (state == AppLifecycleState.resumed && !_isLongPressing) {
      widget.onResume();
    }
  }

  void _setChromeHidden(bool hidden) {
    if (_hideChrome == hidden) return;
    setState(() => _hideChrome = hidden);
    widget.onChromeHiddenChanged?.call(hidden);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth > 0
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (details) {
            if (_isLongPressing) return;
            if (details.localPosition.dx < viewportWidth * 0.28) {
              widget.onPrevious();
            } else {
              widget.onNext();
            }
          },
      onLongPressStart: (_) {
        _isLongPressing = true;
        widget.onPause();
        _chromeHideTimer?.cancel();
        _chromeHideTimer = Timer(const Duration(milliseconds: 250), () {
          if (_isLongPressing && mounted) {
            _setChromeHidden(true);
          }
        });
      },
      onLongPressEnd: (_) {
        _chromeHideTimer?.cancel();
        _isLongPressing = false;
        _setChromeHidden(false);
        widget.onResume();
      },
      onLongPressCancel: () {
        _chromeHideTimer?.cancel();
        if (_isLongPressing) {
          _isLongPressing = false;
          _setChromeHidden(false);
          widget.onResume();
        }
      },
      onVerticalDragUpdate: (details) {
        final nextOffset =
            (_dragOffsetY + details.delta.dy).clamp(-150.0, 300.0);
        if (nextOffset.abs() > 14) {
          widget.onPause();
        }
        setState(() {
          _dragOffsetY = nextOffset;
        });
      },
      onVerticalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0.0;
        if (_dragOffsetY > 120 || velocity > 700) {
          widget.onDismiss();
        } else if (_dragOffsetY < -80 || velocity < -700) {
          setState(() => _dragOffsetY = 0.0);
          widget.onSwipeUpReply();
        } else {
          setState(() => _dragOffsetY = 0.0);
          widget.onResume();
        }
      },
      onVerticalDragCancel: () {
        if (_dragOffsetY != 0.0) {
          setState(() => _dragOffsetY = 0.0);
          widget.onResume();
        }
      },
      child: Transform.translate(
        offset: Offset(0, _dragOffsetY.clamp(0.0, 300.0)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            IgnorePointer(
              ignoring: _hideChrome,
              child: AnimatedOpacity(
                opacity: _hideChrome ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 180),
                child: widget.overlayChrome,
              ),
            ),
          ],
        ),
      ),
    );
      },
    );
  }
}
