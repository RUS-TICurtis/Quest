import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_hq_global_tab.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_hq_inbox_tab.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_hq_link_parser.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_hq_share_sheet.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class FriendQuestChallengeScreen extends ConsumerStatefulWidget {
  final String? initialQuest;
  final String? initialThreadId;
  final String? initialTab;

  const FriendQuestChallengeScreen({
    super.key,
    this.initialQuest,
    this.initialThreadId,
    this.initialTab,
  });

  @override
  ConsumerState<FriendQuestChallengeScreen> createState() =>
      _FriendQuestChallengeScreenState();
}

class _FriendQuestChallengeScreenState
    extends ConsumerState<FriendQuestChallengeScreen>
    with SingleTickerProviderStateMixin {
  static const List<({String text, String category})> _prompts = [
    (text: 'Compliment a stranger or coworker genuinely today.', category: 'Social'),
    (text: 'Send a 10-second voice note sharing one win from this week.', category: 'Social'),
    (text: 'Ask someone a question you have been holding back.', category: 'Social'),
    (text: 'Step outside for a 5-minute walk with no phone.', category: 'Wellness'),
    (text: 'Message a friend you have not spoken to in a month.', category: 'Social'),
    (text: 'Invite a friend to grab coffee or lunch in person this week.', category: 'Social'),
    (text: 'Do a 25-minute deep-focus sprint with zero notifications.', category: 'Focus'),
    (text: 'Share a song that puts you in a great mood in a group chat.', category: 'Social'),
    (text: 'Drink a full glass of water and stretch for 3 minutes.', category: 'Wellness'),
    (text: 'Write down 3 things you are grateful for today.', category: 'Wellness'),
    (text: 'Introduce two friends who should know each other.', category: 'Social'),
    (text: 'Join a live Quest Stage and ask one question.', category: 'Social'),
    (text: 'Take a sunset or sky photo and post it to Stories.', category: 'Wellness'),
    (text: 'Clean up your desk or workspace in 5 minutes flat.', category: 'Focus'),
    (text: 'Celebrate someone else’s win publicly today.', category: 'Social'),
    (text: 'Try a new study spot, cafe, or park near campus.', category: 'Focus'),
  ];

  static const List<({String text, String category, int xp})> _globalQuests = [
    (text: 'Host or join a 20-minute focus session with your guild.', category: 'Focus', xp: 30),
    (text: 'Share a photo from a new spot in your city to Stories.', category: 'Social', xp: 25),
    (text: 'Take a 15-minute phone-free walk and log how you feel.', category: 'Wellness', xp: 20),
    (text: 'Recommend one underrated book, track, or film in a chat.', category: 'Social', xp: 15),
    (text: 'Clear 5 lingering tasks off your to-do list before tonight.', category: 'Focus', xp: 35),
  ];

  static const _filters = ['All', 'Social', 'Focus', 'Wellness'];

  late final TabController _tabController;
  final TextEditingController _customController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _recipientSearchController =
      TextEditingController();

  String _selectedPrompt = _prompts.first.text;
  String? _selectedThreadId;
  String _selectedFilter = 'All';
  bool _isSending = false;

  String get _activeQuestText => _customController.text.trim().isNotEmpty
      ? _customController.text.trim()
      : _selectedPrompt;

  String get _activeCategory {
    if (_customController.text.trim().isNotEmpty) return 'Quest';
    return _prompts
            .where((p) => p.text == _selectedPrompt)
            .map((p) => p.category)
            .firstOrNull ??
        'Quest';
  }

  @override
  void initState() {
    super.initState();
    final initialIndex = switch (widget.initialTab?.toLowerCase()) {
      'inbox' => 1,
      'global' => 2,
      _ => 0,
    };
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: initialIndex,
    );
    if (widget.initialQuest != null && widget.initialQuest!.trim().isNotEmpty) {
      _customController.text = widget.initialQuest!.trim();
    }
    if (widget.initialThreadId != null &&
        widget.initialThreadId!.trim().isNotEmpty) {
      _selectedThreadId = widget.initialThreadId!.trim();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _customController.dispose();
    _searchController.dispose();
    _recipientSearchController.dispose();
    super.dispose();
  }

  Future<void> _pasteQuestLink() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text?.trim() ?? '';
    if (raw.isEmpty || !mounted) return;
    HapticFeedback.selectionClick();
    final parsed = parseQuestHqLink(raw);
    if (parsed == null) {
      _recipientSearchController.text = raw;
      setState(() {});
      return;
    }
    setState(() {
      if (parsed.questText != null) {
        _customController.text = parsed.questText!;
      }
      if (parsed.threadId != null) {
        _selectedThreadId = parsed.threadId;
      }
      if (parsed.recipientHandle != null) {
        _recipientSearchController.text = parsed.recipientHandle!;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Quest loaded from link')),
    );
  }

  Future<void> _sendChallenge() async {
    final text = _activeQuestText;
    final threadId = _selectedThreadId;
    if (threadId == null || text.isEmpty || _isSending) return;

    HapticFeedback.mediumImpact();
    setState(() => _isSending = true);
    try {
      await ref
          .read(chatProvider.notifier)
          .sendMessage(threadId: threadId, text: '🎯 Friend quest: $text');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Quest sent.')),
        );
        Navigator.of(context).pop();
      }
    } catch (error) {
      debugPrint('[FriendQuestChallengeScreen] Send error: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't send. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Widget _buildFilterHeader(AppColorsExtension colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            textCapitalization: TextCapitalization.sentences,
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: colors.textPrimary, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Search quests',
              hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
              prefixIcon: Icon(
                LucideIcons.search,
                size: 18,
                color: colors.textMuted,
              ),
              filled: true,
              fillColor: colors.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, index) {
              final filter = _filters[index];
              final selected = _selectedFilter == filter;
              return ChoiceChip(
                label: Text(filter),
                selected: selected,
                selectedColor: colors.questBlue,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : colors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedFilter = filter);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCatalogList(
    AppColorsExtension colors,
    List<String> filteredPrompts,
  ) {
    if (filteredPrompts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No matching quests.',
            style: TextStyle(color: colors.textMuted, fontSize: 14),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: filteredPrompts.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        thickness: 0.5,
        color: colors.border.withValues(alpha: 0.45),
      ),
      itemBuilder: (_, index) {
        final p = filteredPrompts[index];
        final selected = _selectedPrompt == p && _customController.text.isEmpty;
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            LucideIcons.target,
            size: 18,
            color: selected ? colors.questBlue : colors.textMuted,
          ),
          title: Text(
            p,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          trailing: selected
              ? Icon(LucideIcons.check, size: 18, color: colors.questBlue)
              : null,
          onTap: () {
            HapticFeedback.selectionClick();
            _customController.clear();
            setState(() => _selectedPrompt = p);
          },
        );
      },
    );
  }

  Widget _buildComposerDock(
    AppColorsExtension colors,
    List<ChatThread> threads, {
    required bool isDesktop,
  }) {
    final recipientQuery = _recipientSearchController.text.trim().toLowerCase();
    final filteredThreads = recipientQuery.isEmpty
        ? threads.take(10).toList()
        : threads
            .where((t) => t.name.toLowerCase().contains(recipientQuery))
            .take(10)
            .toList();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: colors.surface,
        border: isDesktop
            ? Border(left: BorderSide(color: colors.border, width: 0.6))
            : Border(top: BorderSide(color: colors.border, width: 0.6)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: isDesktop ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isDesktop) ...[
              Text(
                'Selected quest',
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colors.questBlue.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  _activeQuestText,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            TextField(
              textCapitalization: TextCapitalization.sentences,
              controller: _customController,
              inputFormatters: [LengthLimitingTextInputFormatter(280)],
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: colors.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Write a quest',
                hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                filled: true,
                fillColor: colors.background,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _recipientSearchController,
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: colors.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Search chats or paste link',
                hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: 16,
                  color: colors.textMuted,
                ),
                suffixIcon: IconButton(
                  tooltip: 'Paste link',
                  icon: Icon(
                    LucideIcons.clipboardPaste,
                    size: 16,
                    color: colors.questBlue,
                  ),
                  onPressed: _pasteQuestLink,
                ),
                filled: true,
                fillColor: colors.background,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (filteredThreads.isEmpty)
              Text(
                threads.isEmpty ? 'No chats yet.' : 'No chats found.',
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              )
            else
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: filteredThreads.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final t = filteredThreads[i];
                    final isSelected = _selectedThreadId == t.id;
                    return ChoiceChip(
                      avatar: AppAvatar(
                        name: t.name,
                        avatarUrl: t.avatarUrl,
                        radius: 10,
                      ),
                      label: Text(t.name),
                      selected: isSelected,
                      selectedColor: colors.questBlue,
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : colors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedThreadId = t.id);
                      },
                    );
                  },
                ),
              ),
            if (isDesktop) const Spacer() else const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.questBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _selectedThreadId != null && !_isSending
                        ? _sendChallenge
                        : null,
                    icon: const Icon(LucideIcons.send, size: 17),
                    label: Text(
                      _isSending ? 'Sending…' : 'Send',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    side: BorderSide(color: colors.border),
                    minimumSize: const Size(48, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => QuestHqShareSheet.show(
                    context: context,
                    questText: _activeQuestText,
                    category: _activeCategory,
                  ),
                  child: const Icon(LucideIcons.share2, size: 18),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    final allThreads = ref.watch(chatProvider).value?.threads ?? const [];
    final threads = allThreads
        .where((thread) => !thread.isAiCoach && !thread.isChannel)
        .toList();
    final incomingQuests = extractIncomingQuests(allThreads);

    final query = _searchController.text.trim().toLowerCase();
    final filteredPrompts = _prompts
        .where((p) {
          if (query.isNotEmpty && !p.text.toLowerCase().contains(query)) {
            return false;
          }
          if (_selectedFilter != 'All' && p.category != _selectedFilter) {
            return false;
          }
          return true;
        })
        .map((p) => p.text)
        .toList();

    final filteredGlobal = _globalQuests.where((q) {
      if (query.isNotEmpty && !q.text.toLowerCase().contains(query)) {
        return false;
      }
      if (_selectedFilter != 'All' && q.category != _selectedFilter) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Quest HQ',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: Icon(LucideIcons.share2, color: colors.textPrimary, size: 19),
            onPressed: () => QuestHqShareSheet.show(
              context: context,
              questText: _activeQuestText,
              category: _activeCategory,
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: colors.questBlue,
          unselectedLabelColor: colors.textSecondary,
          indicatorColor: colors.questBlue,
          tabs: [
            const Tab(text: 'Assign'),
            Tab(
              child: Text(
                incomingQuests.isEmpty
                    ? 'Inbox'
                    : 'Inbox (${incomingQuests.length})',
                style: const TextStyle(
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const Tab(text: 'Global'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          if (isDesktop)
            Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      _buildFilterHeader(colors),
                      Expanded(
                        child: _buildCatalogList(colors, filteredPrompts),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 360,
                  child: _buildComposerDock(colors, threads, isDesktop: true),
                ),
              ],
            )
          else
            Column(
              children: [
                _buildFilterHeader(colors),
                Expanded(child: _buildCatalogList(colors, filteredPrompts)),
                _buildComposerDock(colors, threads, isDesktop: false),
              ],
            ),
          QuestHqInboxTab(quests: incomingQuests),
          Column(
            children: [
              _buildFilterHeader(colors),
              Expanded(
                child: QuestHqGlobalTab(
                  quests: filteredGlobal,
                  onAssign: (text) {
                    setState(() => _customController.text = text);
                    _tabController.animateTo(0);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
