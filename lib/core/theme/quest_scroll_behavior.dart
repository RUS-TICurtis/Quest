import 'dart:ui';

import 'package:flutter/material.dart';

/// App-wide scroll behavior enabling mouse-drag scrolling on desktop
/// alongside touch, trackpad, and stylus gestures.
class QuestScrollBehavior extends MaterialScrollBehavior {
  const QuestScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.unknown,
  };
}
