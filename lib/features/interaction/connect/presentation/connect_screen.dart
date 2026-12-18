import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
  bool _titlePillOpen = false;
  double _appBarDragDeltaX = 0.0;
  double _headerDragDeltaY = 0.0;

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
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // 1. Swipeable Pinned Top AppBar (54dp):
                //    Title + Stories (compressed & expanded) beside Chats +
                //    Search icon pinned on the extreme right.
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => _appBarDragDeltaX = 0.0,
                  onHorizontalDragUpdate: (d) => _appBarDragDeltaX += d.delta.dx,
                  onHorizontalDragEnd: _handleAppBarHorizontalSwipeEnd,
                  onVerticalDragStart: isOnChats
                      ? (_) => _headerDragDeltaY = 0.0
                      : null,
                  onVerticalDragUpdate: isOnChats
                      ? (d) {
                          _headerDragDeltaY += d.delta.dy;
                          if (_headerDragDeltaY >= 18 && !_storiesExpanded) {
                            _headerDragDeltaY = 0.0;
                            HapticFeedback.selectionClick();
                            setState(() => _storiesExpanded = true);
                          } else if (_headerDragDeltaY <= -18 &&
                              _storiesExpanded) {
                            _headerDragDeltaY = 0.0;
                            HapticFeedback.selectionClick();
                            setState(() => _storiesExpanded = false);
                          }
                        }
                      : null,
                  child: SizedBox(
                    height: 54,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _titlePillOpen = !_titlePillOpen);
                            },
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
                          if (isDesktop) ...[
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'Previous pillar',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              icon: Icon(
                                LucideIcons.chevronLeft,
                                size: 16,
                                color: activeIndex > 0
                                    ? colors.textSecondary
                                    : colors.textMuted.withValues(alpha: 0.35),
                              ),
                              onPressed: activeIndex > 0
                                  ? () {
                                      HapticFeedback.selectionClick();
                                      ref
                                          .read(
                                            connectActiveTabProvider.notifier,
                                          )
                                          .step(-1);
                                    }
                                  : null,
                            ),
                            IconButton(
                              tooltip: 'Next pillar',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              icon: Icon(
                                LucideIcons.chevronRight,
                                size: 16,
                                color:
                                    activeIndex < ConnectPillar.values.length - 1
                                    ? colors.textSecondary
                                    : colors.textMuted.withValues(alpha: 0.35),
                              ),
                              onPressed:
                                  activeIndex < ConnectPillar.values.length - 1
                                  ? () {
                                      HapticFeedback.selectionClick();
                                      ref
                                          .read(
                                            connectActiveTabProvider.notifier,
                                          )
                                          .step(1);
                                    }
                                  : null,
                            ),
                          ],
                          if (isOnChats) ...[
                            const SizedBox(width: 10),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 180),
                              child: !showExpandedStories
                                  ? CollapsedStoriesMiniStack(
                                      key: const ValueKey('stories_mini_stack'),
                                      onTapToggle: () {
                                        setState(() => _storiesExpanded = true);
                                      },
                                    )
                                  : const SizedBox.shrink(
                                      key: ValueKey('stories_mini_hidden'),
                                    ),
                            ),
                          ],
                          const Spacer(),
                          IconButton(
                            tooltip: 'Search Quest',
                            icon: Icon(
                              LucideIcons.search,
                              color: colors.textPrimary,
                              size: 20,
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              context.push('/explore/search');
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 2. Expanded Stories Shelf (moves directly underneath Chats;
                //    starts with My Story + followed by other users at 50px;
                //    pull up on the shelf to collapse)
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragStart: (_) => _headerDragDeltaY = 0.0,
                  onVerticalDragUpdate: (d) {
                    _headerDragDeltaY += d.delta.dy;
                    if (_headerDragDeltaY <= -18 && _storiesExpanded) {
                      _headerDragDeltaY = 0.0;
                      HapticFeedback.selectionClick();
                      setState(() => _storiesExpanded = false);
                    }
                  },
                  child: TelegramStoriesShelf(expanded: showExpandedStories),
                ),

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
            if (_titlePillOpen)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => setState(() => _titlePillOpen = false),
                  child: const SizedBox.expand(),
                ),
              ),
            Positioned(
              top: 56,
              left: 14,
              child: IgnorePointer(
                ignoring: !_titlePillOpen,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  offset: _titlePillOpen
                      ? Offset.zero
                      : const Offset(0, -0.25),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: _titlePillOpen ? 1.0 : 0.0,
                    child: ConnectPillarSwitcherPill(
                      activeIndex: activeIndex,
                      onSelect: (pillarIdx) {
                        ref
                            .read(connectActiveTabProvider.notifier)
                            .select(pillarIdx);
                        setState(() => _titlePillOpen = false);
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
