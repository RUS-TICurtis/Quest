import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/explore/data/global_search_repository.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/ngl_link_parser.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class NglRecipient {
  final String userId;
  final String displayName;
  final String? handle;
  final String? avatarUrl;

  const NglRecipient({
    required this.userId,
    required this.displayName,
    this.handle,
    this.avatarUrl,
  });
}

/// Compact recipient picker supporting instant filtering of recent DM threads,
/// global user search, and pasting `qwst.run/ngl/<handle>` links or `@handles`.
class NglRecipientPicker extends ConsumerStatefulWidget {
  final NglRecipient? selected;
  final ValueChanged<NglRecipient?> onSelected;
  final String? initialHandle;

  const NglRecipientPicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.initialHandle,
  });

  @override
  ConsumerState<NglRecipientPicker> createState() => _NglRecipientPickerState();
}

class _NglRecipientPickerState extends ConsumerState<NglRecipientPicker> {
  final TextEditingController _queryController = TextEditingController();
  Timer? _debounce;
  List<UserSearchResult> _remoteUsers = const [];
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    final handle = widget.initialHandle?.trim();
    if (handle != null && handle.isNotEmpty) {
      _queryController.text = '@$handle';
      _runSearch(handle, autoSelectExact: true);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    _debounce?.cancel();
    final parsedHandle = parseQuestNglHandle(raw);
    final query = (parsedHandle ?? raw).trim();
    if (query.isEmpty) {
      setState(() {
        _remoteUsers = const [];
        _searching = false;
      });
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 280),
      () => _runSearch(query, autoSelectExact: parsedHandle != null),
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty || !mounted) return;
    HapticFeedback.selectionClick();
    _queryController.text = text;
    final parsedHandle = parseQuestNglHandle(text);
    await _runSearch(parsedHandle ?? text, autoSelectExact: parsedHandle != null);
  }

  Future<void> _runSearch(String query, {bool autoSelectExact = false}) async {
    if (!mounted) return;
    setState(() => _searching = true);
    final results = await ref
        .read(globalSearchRepositoryProvider)
        .searchUsers(query: query);
    if (!mounted) return;
    setState(() {
      _remoteUsers = results;
      _searching = false;
    });

    if (autoSelectExact && results.isNotEmpty) {
      final lower = query.toLowerCase();
      final exactMatches = results.where(
        (u) => (u.username ?? '').toLowerCase() == lower,
      );
      if (exactMatches.isNotEmpty) {
        final exact = exactMatches.first;
        widget.onSelected(
          NglRecipient(
            userId: exact.id,
            displayName: exact.name,
            handle: exact.username,
            avatarUrl: exact.avatarUrl,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final allThreads = ref.watch(chatProvider).value?.threads ?? [];
    final recentDms = allThreads
        .where(
          (t) =>
              !t.isAiCoach &&
              !t.isChannel &&
              !t.isGroup &&
              t.otherUserId != null &&
              t.otherUserId!.isNotEmpty,
        )
        .map(
          (t) => NglRecipient(
            userId: t.otherUserId!,
            displayName: t.name,
            avatarUrl: t.avatarUrl,
          ),
        )
        .toList();

    final query = _queryController.text.trim().toLowerCase();
    final filteredDms = query.isEmpty
        ? recentDms.take(8).toList()
        : recentDms
            .where((r) => r.displayName.toLowerCase().contains(query))
            .take(6)
            .toList();

    final seenIds = <String>{for (final r in filteredDms) r.userId};
    final remoteOptions = _remoteUsers
        .where((u) => !seenIds.contains(u.id))
        .take(6)
        .map(
          (u) => NglRecipient(
            userId: u.id,
            displayName: u.name,
            handle: u.username,
            avatarUrl: u.avatarUrl,
          ),
        )
        .toList();

    final options = [...filteredDms, ...remoteOptions];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.selected != null) ...[
          InputChip(
            avatar: AppAvatar(
              name: widget.selected!.displayName,
              avatarUrl: widget.selected!.avatarUrl,
              radius: 10,
            ),
            label: Text(
              widget.selected!.handle?.isNotEmpty == true
                  ? '${widget.selected!.displayName} (@${widget.selected!.handle})'
                  : widget.selected!.displayName,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            backgroundColor: colors.questBlue,
            deleteIconColor: Colors.white,
            onDeleted: () => widget.onSelected(null),
          ),
          const SizedBox(height: 8),
        ],
        TextField(
          controller: _queryController,
          onChanged: _onQueryChanged,
          style: TextStyle(color: colors.textPrimary, fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Search name, @handle, or paste link',
            hintStyle: TextStyle(color: colors.textMuted, fontSize: 13.5),
            prefixIcon: Icon(
              LucideIcons.search,
              size: 18,
              color: colors.textMuted,
            ),
            suffixIcon: IconButton(
              tooltip: 'Paste link',
              icon: Icon(
                LucideIcons.clipboardPaste,
                size: 18,
                color: colors.questBlue,
              ),
              onPressed: _pasteFromClipboard,
            ),
            filled: true,
            fillColor: colors.surface,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: colors.questBlue.withValues(alpha: 0.7),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_searching)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (options.isEmpty && !_searching)
          Text(
            query.isEmpty ? 'No chats yet.' : 'No users found.',
            style: TextStyle(color: colors.textMuted, fontSize: 13),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: options.map((r) {
              final isSelected = widget.selected?.userId == r.userId;
              return ChoiceChip(
                avatar: AppAvatar(
                  name: r.displayName,
                  avatarUrl: r.avatarUrl,
                  radius: 10,
                ),
                label: Text(
                  r.handle?.isNotEmpty == true ? '@${r.handle}' : r.displayName,
                ),
                selected: isSelected,
                selectedColor: colors.questBlue,
                labelStyle: TextStyle(
                  color: isSelected ? Colors.white : colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  widget.onSelected(r);
                },
              );
            }).toList(),
          ),
      ],
    );
  }
}
