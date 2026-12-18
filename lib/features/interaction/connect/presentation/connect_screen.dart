import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/connect/data/connect_tab_provider.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/collapsible_stories_header.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_connection_status.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_pillar_switcher_pill.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/messages_screen.dart';
import 'package:quest/features/society/communities/presentation/communities_screen.dart';
import 'package:quest/features/society/events/presentation/events_screen.dart';
import 'package:quest/features/world/radar/presentation/radar_screen.dart';

class ConnectScreen extends ConsumerStatefulWidget {
  final String? initialTab;

  const ConnectScreen({super.key, this.initialTab});

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  /// Stories remain collapsed in the AppBar by default and expand on tap or
  /// downward pull gesture.
  bool _storiesExpanded = false;
  bool _isSearchOpen = false;
  double _appBarDragDeltaX = 0.0;

  @override
  void initState() {
    super.initState();
    final initialIndex = widget.initialTab != null
        ? ConnectPillar.resolveRouteTab(widget.initialTab)
        : ref.read(connectActiveTabProvider);

    _tabController = TabController(
      length: ConnectPillar.values.length,
      vsync: this,
      initialIndex: initialIndex,
    );

    if (widget.initialTab != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(connectActiveTabProvider.notifier).select(initialIndex);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant ConnectScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null) {
      final newIndex = ConnectPillar.resolveRouteTab(widget.initialTab);
      ref.read(connectActiveTabProvider.notifier).select(newIndex);
    }
  }

  void _syncControllerTo(int index) {
    if (_tabController.index != index) {
      _tabController.animateTo(index);
    }
    if (index != ConnectPillar.chats.index) {
      if (_isSearchOpen || _storiesExpanded) {
        setState(() {
          _isSearchOpen = false;
          _storiesExpanded = false;
        });
      }
    }
  }

  void _handleAppBarHorizontalSwipeEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    int delta = 0;

    // Swiping left (negative velocity/delta) moves to the next pillar;
    // swiping right (positive) moves to the previous pillar.
    if (velocity < -220 || _appBarDragDeltaX < -36) {
      delta = 1;
    } else if (velocity > 220 || _appBarDragDeltaX > 36) {
      delta = -1;
    }
    _appBarDragDeltaX = 0.0;

    if (delta == 0) return;

    final current = ref.read(connectActiveTabProvider);
    final next = (current + delta).clamp(0, ConnectPillar.values.length - 1);
    if (next != current) {
      HapticFeedback.selectionClick();
      ref.read(connectSwitcherPillOpenProvider.notifier).close();
      ref.read(connectActiveTabProvider.notifier).select(next);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final activeIndex = ref.watch(connectActiveTabProvider);
    final syncStatus = ref.watch(connectSyncStatusProvider);

    ref.listen<int>(connectActiveTabProvider, (_, next) {
      _syncControllerTo(next);
    });

    final activePillar = ConnectPillar.fromIndex(activeIndex);
    final isOnChats = activePillar == ConnectPillar.chats;
    final showExpandedStories = isOnChats && _storiesExpanded;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Swipeable Pinned Top AppBar (50dp):
            //    Horizontal swipe swaps Chats ↔ Guilds ↔ Events ↔ Radar.
            //    Displays live connection title, 4-dot pillar indicator,
            //    minimalist Stories avatar stack, and Chats search toggle.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) => _appBarDragDeltaX = 0.0,
              onHorizontalDragUpdate: (d) => _appBarDragDeltaX += d.delta.dx,
              onHorizontalDragEnd: _handleAppBarHorizontalSwipeEnd,
              child: SizedBox(
                height: 50,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Flexible(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConnectAppBarTitle(
                              idleTitle: activePillar.title,
                              status: syncStatus,
                            ),
                            const SizedBox(height: 3),
                            ConnectPillarDots(
                              activeIndex: activeIndex,
                              count: ConnectPillar.values.length,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      CollapsedStoriesMiniStack(
                        isExpanded: showExpandedStories,
                        onTapToggle: () {
                          if (!isOnChats) {
                            ref
                                .read(connectActiveTabProvider.notifier)
                                .select(ConnectPillar.chats.index);
                            setState(() => _storiesExpanded = true);
                          } else {
                            setState(
                              () => _storiesExpanded = !_storiesExpanded,
                            );
                          }
                        },
                      ),
                      const Spacer(),
                      if (isOnChats)
                        IconButton(
                          tooltip: _isSearchOpen
                              ? 'Close search'
                              : 'Search chats',
                          icon: Icon(
                            _isSearchOpen ? LucideIcons.x : LucideIcons.search,
                            color: colors.textPrimary,
                            size: 20,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() => _isSearchOpen = !_isSearchOpen);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // 2. Collapsible Stories Shelf (collapsed by default; expands on
            //    AppBar avatar stack tap or pull-down gesture on Chats)
            TelegramStoriesShelf(expanded: showExpandedStories),

            // 3. Full-height Hub Content View (no inline 4-pillar TabBar!)
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (!isOnChats) return false;
                  if (notification.metrics.axis != Axis.vertical) {
                    return false;
                  }
                  if (notification is OverscrollNotification &&
                      notification.overscroll < -14 &&
                      !_storiesExpanded) {
                    HapticFeedback.selectionClick();
                    setState(() => _storiesExpanded = true);
                  } else if (notification is ScrollUpdateNotification &&
                      notification.metrics.pixels <= 0 &&
                      (notification.scrollDelta ?? 0) < -10 &&
                      !_storiesExpanded) {
                    HapticFeedback.selectionClick();
                    setState(() => _storiesExpanded = true);
                  } else if (notification is ScrollUpdateNotification &&
                      notification.metrics.pixels > 28 &&
                      _storiesExpanded) {
                    setState(() => _storiesExpanded = false);
                  }
                  return false;
                },
                child: TabBarView(
                  controller: _tabController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    MessagesScreen(showSearchBar: _isSearchOpen),
                    const CommunitiesScreen(),
                    const EventsScreen(),
                    const RadarScreen(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
