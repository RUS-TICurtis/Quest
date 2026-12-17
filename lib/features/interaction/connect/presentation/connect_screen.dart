import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/messages_screen.dart';
import 'package:quest/features/society/communities/presentation/communities_screen.dart';
import 'package:quest/features/society/events/presentation/events_screen.dart';
import 'package:quest/features/world/radar/presentation/radar_screen.dart';
import 'package:quest/features/interaction/home/presentation/widgets/stories_bar.dart';

class ConnectScreen extends ConsumerStatefulWidget {
  final String? initialTab;

  const ConnectScreen({super.key, this.initialTab});

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _storiesExpanded = false;

  final List<_ConnectTabItem> _tabs = const [
    _ConnectTabItem(title: 'Chats', icon: LucideIcons.messageCircle),
    _ConnectTabItem(title: 'Guilds', icon: LucideIcons.users),
    _ConnectTabItem(title: 'Events', icon: LucideIcons.calendar),
    _ConnectTabItem(title: 'Radar', icon: LucideIcons.radar),
  ];

  @override
  void initState() {
    super.initState();
    final initialIndex = _resolveInitialIndex(widget.initialTab);
    _tabController = TabController(
      length: _tabs.length,
      vsync: this,
      initialIndex: initialIndex,
    );
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant ConnectScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab && widget.initialTab != null) {
      final newIndex = _resolveInitialIndex(widget.initialTab);
      if (newIndex != _tabController.index) {
        _tabController.animateTo(newIndex);
      }
    }
  }

  int _resolveInitialIndex(String? tabName) {
    switch (tabName?.toLowerCase()) {
      case 'communities':
      case 'guilds':
        return 1;
      case 'events':
        return 2;
      case 'radar':
        return 3;
      case 'messages':
      case 'chats':
      default:
        return 0;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider).value;
    final unreadMessages =
        chatState?.threads.fold<int>(0, (sum, t) => sum + t.unreadCount) ?? 0;

    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        toolbarHeight: 0,
        backgroundColor: context.colors.background,
        elevation: 0,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 860;
            final showStories = isDesktop || _storiesExpanded;
            return Column(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragEnd: (details) {
                    if (isDesktop) return;
                    final v = details.primaryVelocity ?? 0;
                    if (v > 120 && !_storiesExpanded) {
                      HapticFeedback.selectionClick();
                      setState(() => _storiesExpanded = true);
                    } else if (v < -120 && _storiesExpanded) {
                      HapticFeedback.selectionClick();
                      setState(() => _storiesExpanded = false);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: StoriesBar(isCompact: !showStories),
                  ),
                ),
            // Segmented Connect Hub Tabs
            Container(
              height: 42,
              margin: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.colors.border),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                indicator: BoxDecoration(
                  color: context.colors.questBlue,
                  borderRadius: BorderRadius.circular(12),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: context.colors.textMuted,
                labelStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
                onTap: (_) => HapticFeedback.selectionClick(),
                tabs: List.generate(_tabs.length, (i) {
                  final tab = _tabs[i];
                  final hasUnread = i == 0 && unreadMessages > 0;
                  return Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(tab.icon, size: 14),
                          const SizedBox(width: 3.5),
                          Text(tab.title),
                          if (hasUnread) ...[
                            const SizedBox(width: 3),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4.5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: context.colors.crimson,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$unreadMessages',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 8),
            // Hub Content View
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (isDesktop) return false;
                  if (notification is OverscrollNotification &&
                      notification.overscroll < -16 &&
                      !_storiesExpanded) {
                    HapticFeedback.selectionClick();
                    setState(() => _storiesExpanded = true);
                  } else if (notification is ScrollUpdateNotification &&
                      notification.metrics.pixels < -28 &&
                      !_storiesExpanded) {
                    HapticFeedback.selectionClick();
                    setState(() => _storiesExpanded = true);
                  } else if (notification is ScrollUpdateNotification &&
                      notification.metrics.pixels > 48 &&
                      _storiesExpanded) {
                    setState(() => _storiesExpanded = false);
                  }
                  return false;
                },
                child: TabBarView(
                  controller: _tabController,
                  physics: const NeverScrollableScrollPhysics(), // stable inner tabs
                  children: const [
                    MessagesScreen(),
                    CommunitiesScreen(),
                    EventsScreen(),
                    RadarScreen(),
                  ],
                ),
              ),
            ),
          ],
        );
          },
        ),
      ),
    );
  }
}

class _ConnectTabItem {
  final String title;
  final IconData icon;
  const _ConnectTabItem({required this.title, required this.icon});
}
