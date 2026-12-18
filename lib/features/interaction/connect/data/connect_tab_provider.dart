import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The four pillars inside the Connect hub, accessible via the bottom-nav
/// floating switcher pill or horizontal AppBar swipe gestures.
enum ConnectPillar {
  chats(title: 'Chats', icon: LucideIcons.messageCircle),
  guilds(title: 'Guilds', icon: LucideIcons.users),
  events(title: 'Events', icon: LucideIcons.calendar),
  radar(title: 'Radar', icon: LucideIcons.radar);

  final String title;
  final IconData icon;

  const ConnectPillar({
    required this.title,
    required this.icon,
  });

  static ConnectPillar fromIndex(int index) {
    final clamped = index.clamp(0, values.length - 1);
    return values[clamped];
  }

  static int resolveRouteTab(String? tabName) {
    switch (tabName?.toLowerCase()) {
      case 'communities':
      case 'guilds':
        return guilds.index;
      case 'events':
        return events.index;
      case 'radar':
        return radar.index;
      case 'messages':
      case 'chats':
      default:
        return chats.index;
    }
  }
}

class ConnectActiveTabNotifier extends Notifier<int> {
  @override
  int build() => ConnectPillar.chats.index;

  void select(int index) {
    final clamped = index.clamp(0, ConnectPillar.values.length - 1);
    if (state != clamped) {
      state = clamped;
    }
  }

  void step(int delta) {
    final next = (state + delta).clamp(0, ConnectPillar.values.length - 1);
    if (next != state) {
      state = next;
    }
  }
}

/// Active pillar index (`0=Chats`, `1=Guilds`, `2=Events`, `3=Radar`) shared
/// between `MainShell` (bottom nav pill) and `ConnectScreen` (AppBar swipe).
final connectActiveTabProvider =
    NotifierProvider<ConnectActiveTabNotifier, int>(
  ConnectActiveTabNotifier.new,
);

class ConnectSwitcherPillNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;
  void close() => state = false;
  void toggle() => state = !state;
}

/// Controls visibility of the floating Connect pillar switcher pill above the
/// Connect nav bar button.
final connectSwitcherPillOpenProvider =
    NotifierProvider<ConnectSwitcherPillNotifier, bool>(
  ConnectSwitcherPillNotifier.new,
);
