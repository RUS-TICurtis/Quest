import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/data/call_log_repository.dart';
import 'package:quest/features/interaction/connect/data/connect_tab_provider.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/collapsible_stories_header.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_connection_status.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_stories_sub_row.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_top_tab_bar.dart';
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

  /// Stories remain collapsed in the slim sub-row by default and expand on
  /// tap or downward pull gesture.
  bool _storiesExpanded = false;
  bool _isSearchOpen = false;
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

  void _handleSearchTap(ConnectPillar activePillar) {
    if (activePillar == ConnectPillar.chats) {
      setState(() => _isSearchOpen = !_isSearchOpen);
      return;
    }
    context.push('/explore/search?tab=${activePillar.name}');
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
    final unreadMissedCalls =
        ref.watch(unreadMissedCallsCountProvider).value ?? 0;

    ref.listen<int>(connectActiveTabProvider, (_, next) {
      _syncControllerTo(next);
    });

    final activePillar = ConnectPillar.fromIndex(activeIndex);
    final isOnChats = activePillar == ConnectPillar.chats;
    final showExpandedStories = isOnChats && _storiesExpanded;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktopSplitChats = isOnChats && screenWidth >= 860;

    final connectHeader = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Pinned 4-Tab Text-Only Top Bar (Chats | Guilds | Events | Radar)
        //    with Calls history badge + contextual Search icon on the right.
        ConnectTopTabBar(
          activeIndex: activeIndex,
          isSearchActive: isOnChats && _isSearchOpen,
          unreadMissedCalls: unreadMissedCalls,
          onSelect: (index) {
            ref.read(connectActiveTabProvider.notifier).select(index);
          },
          onCallsTap: () => context.push('/calls'),
          onSearchTap: () => _handleSearchTap(activePillar),
        ),

        // 2. WhatsApp-style slim Stories sub-row (Chats only) with overlapping
        //    tiny avatars + subtle syncing indicator; tap or drag down to expand.
        GestureDetector(
          behavior: HitTestBehavior.translucent,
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
                  } else if (_headerDragDeltaY <= -18 && _storiesExpanded) {
                    _headerDragDeltaY = 0.0;
                    HapticFeedback.selectionClick();
                    setState(() => _storiesExpanded = false);
                  }
                }
              : null,
          child: ConnectStoriesSubRow(
            visible: isOnChats && !showExpandedStories,
            syncStatus: syncStatus,
            onExpandStories: () => setState(() => _storiesExpanded = true),
          ),
        ),

        // 3. Expanded Stories Shelf (moves directly underneath Chats;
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
        if (isDesktopSplitChats)
          Divider(
            height: 1,
            thickness: 1,
            color: colors.border.withValues(alpha: 0.45),
          ),
      ],
    );

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            if (!isDesktopSplitChats) connectHeader,

            // 4. Full-height Hub Content View
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (!isOnChats || isDesktopSplitChats) return false;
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
                    MessagesScreen(
                      showSearchBar: _isSearchOpen,
                      desktopListHeader: isDesktopSplitChats
                          ? connectHeader
                          : null,
                    ),
                    const CommunitiesScreen(),
                    const EventsScreen(),
                    RadarScreen(
                      onBack: () => _tabController.animateTo(0),
                    ),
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
