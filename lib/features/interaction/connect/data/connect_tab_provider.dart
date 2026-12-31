import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The four pillars inside the Connect hub, accessible via `ConnectTopTabBar`.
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
    final len = ConnectPillar.values.length;
    final next = (state + delta) % len;
    if (next != state) {
      state = next;
    }
  }
}

/// Active pillar index (`0=Chats`, `1=Guilds`, `2=Events`, `3=Radar`) shared
/// between `MainShell` and `ConnectScreen`.
final connectActiveTabProvider =
    NotifierProvider<ConnectActiveTabNotifier, int>(
  ConnectActiveTabNotifier.new,
);
