import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/presentation/widgets/search_user_card.dart';
import 'package:quest/features/interaction/explore/presentation/widgets/search_quest_card.dart';
import 'package:quest/features/interaction/explore/presentation/widgets/search_event_card.dart';
import 'package:quest/features/interaction/explore/presentation/widgets/search_community_card.dart';
import 'package:quest/features/interaction/explore/data/global_search_repository.dart';
import 'package:quest/features/interaction/explore/data/global_search_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/society/communities/data/communities_provider.dart';
import 'package:quest/features/society/events/data/events_provider.dart';

// Alias for seamless routing and backwards compatibility
typedef GlobalSearchScreen = UserSearchScreen;

class UserSearchScreen extends ConsumerStatefulWidget {
  final String? initialTab;

  const UserSearchScreen({super.key, this.initialTab});

  static int resolveInitialTabIndex(String? tab) {
    switch (tab?.toLowerCase()) {
      case 'users':
      case 'chats':
        return 1;
      case 'quests':
        return 2;
      case 'events':
        return 3;
      case 'guilds':
      case 'communities':
        return 4;
      case 'radar':
      case 'all':
      default:
        return 0;
    }
  }

  @override
  ConsumerState<UserSearchScreen> createState() => _UserSearchScreenState();
}

class _UserSearchScreenState extends ConsumerState<UserSearchScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  late TabController _tabController;

  static const List<String> archetypes = [
    'All',
    'Adventurer',
    'Leader',
    'Organizer',
    'Creator',
    'Connector',
    'Strategist',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: UserSearchScreen.resolveInitialTabIndex(widget.initialTab),
    );
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        HapticFeedback.selectionClick();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _dismissKeyboard() {
    _searchFocusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final searchState = ref.watch(globalSearchProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: context.colors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildSearchHeader(context, isDark),
            _buildTabBar(context),
            // Sub-bar for archetype filtering when Users tab is selected
            if (_tabController.index == 1) _buildArchetypeChips(searchState),
            Expanded(
              child: searchState.isLoading
                  ? Center(
                      child: CircularProgressIndicator(
                        color: context.colors.questBlue,
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildAllTab(searchState),
                        _buildUsersTab(searchState),
                        _buildQuestsTab(searchState),
                        _buildEventsTab(searchState),
                        _buildCommunitiesTab(searchState),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchHeader(BuildContext context, bool isDark) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 10),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () {
              HapticFeedback.selectionClick();
              _dismissKeyboard();
              Navigator.of(context).pop();
            },
            icon: Icon(
              LucideIcons.arrowLeft,
              color: colors.textPrimary,
              size: 21,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: colors.border.withValues(alpha: 0.7),
                  width: 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.search,
                      size: 18,
                      color: colors.questBlue,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        textCapitalization: TextCapitalization.sentences,
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        autofocus: true,
                        showCursor: true,
                        cursorColor: colors.questBlue,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          color: colors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: "Search users, quests, events...",
                          hintStyle: TextStyle(
                            fontSize: 14,
                            color: colors.textMuted,
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onChanged: (value) {
                          setState(() {});
                          ref
                              .read(globalSearchProvider.notifier)
                              .onQueryChanged(value);
                        },
                      ),
                    ),
                    if (_searchController.text.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          _searchController.clear();
                          setState(() {});
                          ref
                              .read(globalSearchProvider.notifier)
                              .clearSearch();
                        },
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: colors.textMuted.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            LucideIcons.x,
                            size: 14,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: IntrinsicWidth(
        child: Container(
          height: 38,
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.border),
          ),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.center,
            indicatorSize: TabBarIndicatorSize.tab,
            dividerColor: Colors.transparent,
            indicator: BoxDecoration(
              color: colors.questBlue,
              borderRadius: BorderRadius.circular(16),
            ),
            labelColor: Colors.white,
            unselectedLabelColor: colors.textMuted,
            labelPadding: const EdgeInsets.symmetric(horizontal: 12),
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 12,
            ),
            tabs: const [
              Tab(height: 32, text: 'All'),
              Tab(height: 32, text: 'Users'),
              Tab(height: 32, text: 'Quests'),
              Tab(height: 32, text: 'Events'),
              Tab(height: 32, text: 'Guilds'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildArchetypeChips(GlobalSearchState searchState) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: archetypes.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final archetype = archetypes[index];
          final isSelected = searchState.selectedArchetype == archetype;
          return FilterChip(
            selected: isSelected,
            label: Text(archetype == 'All' ? 'All Archetypes' : archetype),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? Colors.white : context.colors.textSecondary,
            ),
            backgroundColor: context.colors.card,
            selectedColor: context.colors.questBlue,
            checkmarkColor: Colors.white,
            side: BorderSide(
              color: isSelected
                  ? context.colors.questBlue
                  : context.colors.border,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            onSelected: (_) {
              HapticFeedback.lightImpact();
              ref
                  .read(globalSearchProvider.notifier)
                  .setArchetypeFilter(archetype);
            },
          );
        },
      ),
    );
  }

  Widget _buildAllTab(GlobalSearchState searchState) {
    final results = searchState.results;

    if (results.isEmpty) {
      return _buildEmptyState(
        searchState.isTrending
            ? "No trending items found right now."
            : "No matches found for '${searchState.query}'.",
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (searchState.isTrending)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Icon(LucideIcons.zap, color: context.colors.gold, size: 20),
                const SizedBox(width: 6),
                Text(
                  "Trending on Quest",
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),

        // Users Section
        if (results.users.isNotEmpty) ...[
          _buildSectionHeader(
            title: "Users",
            count: results.users.length,
            onSeeAll: () {
              HapticFeedback.lightImpact();
              _tabController.animateTo(1);
            },
          ),
          ...results.users
              .take(3)
              .map((user) => _buildUserCard(user)),
          const SizedBox(height: 16),
        ],

        // Quests Section
        if (results.quests.isNotEmpty) ...[
          _buildSectionHeader(
            title: "Quests",
            count: results.quests.length,
            onSeeAll: () {
              HapticFeedback.lightImpact();
              _tabController.animateTo(2);
            },
          ),
          ...results.quests
              .take(3)
              .map((quest) => _buildQuestCard(quest)),
          const SizedBox(height: 16),
        ],

        // Events Section
        if (results.events.isNotEmpty) ...[
          _buildSectionHeader(
            title: "Events",
            count: results.events.length,
            onSeeAll: () {
              HapticFeedback.lightImpact();
              _tabController.animateTo(3);
            },
          ),
          ...results.events
              .take(2)
              .map((event) => _buildEventCard(event)),
          const SizedBox(height: 16),
        ],

        // Communities Section
        if (results.communities.isNotEmpty) ...[
          _buildSectionHeader(
            title: "Guilds & Communities",
            count: results.communities.length,
            onSeeAll: () {
              HapticFeedback.lightImpact();
              _tabController.animateTo(4);
            },
          ),
          ...results.communities
              .take(2)
              .map((c) => _buildCommunityCard(c)),
        ],
      ],
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required int count,
    required VoidCallback onSeeAll,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: context.colors.card,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: context.colors.border),
                ),
                child: Text(
                  count.toString(),
                  style: TextStyle(
                    color: context.colors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          GestureDetector(
            onTap: onSeeAll,
            child: Row(
              children: [
                Text(
                  "See All",
                  style: TextStyle(
                    color: context.colors.questBlue,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Icon(
                  LucideIcons.chevronRight,
                  color: context.colors.questBlue,
                  size: 16,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUsersTab(GlobalSearchState searchState) {
    final users = searchState.results.users;
    if (users.isEmpty) {
      return _buildEmptyState(
        searchState.isTrending
            ? "No creators or adventurers found."
            : "No users found matching '${searchState.query}'.",
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: users.length,
      itemBuilder: (context, index) => _buildUserCard(users[index]),
    );
  }

  Widget _buildQuestsTab(GlobalSearchState searchState) {
    final quests = searchState.results.quests;
    if (quests.isEmpty) {
      return _buildEmptyState(
        searchState.isTrending
            ? "No daily quests available."
            : "No quests found matching '${searchState.query}'.",
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: quests.length,
      itemBuilder: (context, index) => _buildQuestCard(quests[index]),
    );
  }

  Widget _buildEventsTab(GlobalSearchState searchState) {
    final events = searchState.results.events;
    if (events.isEmpty) {
      return _buildEmptyState(
        searchState.isTrending
            ? "No upcoming events found."
            : "No events found matching '${searchState.query}'.",
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: events.length,
      itemBuilder: (context, index) => _buildEventCard(events[index]),
    );
  }

  Widget _buildCommunitiesTab(GlobalSearchState searchState) {
    final communities = searchState.results.communities;
    if (communities.isEmpty) {
      return _buildEmptyState(
        searchState.isTrending
            ? "No communities discovered."
            : "No communities found matching '${searchState.query}'.",
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: communities.length,
      itemBuilder: (context, index) => _buildCommunityCard(communities[index]),
    );
  }

  Widget _buildUserCard(UserSearchResult user) => SearchUserCard(
        user: user,
        onDismissKeyboard: _dismissKeyboard,
      );

  Widget _buildQuestCard(QuestItem quest) => SearchQuestCard(quest: quest);

  Widget _buildEventCard(Event event) => SearchEventCard(
        event: event,
        onDismissKeyboard: _dismissKeyboard,
      );

  Widget _buildCommunityCard(Community community) => SearchCommunityCard(
        community: community,
        onDismissKeyboard: _dismissKeyboard,
      );

  Widget _buildEmptyState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: context.colors.card,
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.border),
              ),
              child: Icon(
                LucideIcons.search,
                size: 40,
                color: context.colors.textMuted,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.textSecondary,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
