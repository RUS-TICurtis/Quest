import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Reusable multi-select contact picker with an animated horizontal
/// selected-avatar chip rail. Used by Group Step 1 and Channel Step 3.
class ContactPickerStep extends StatefulWidget {
  final List<Map<String, dynamic>> users;
  final Set<String> selectedUserIds;
  final List<Map<String, dynamic>> selectedUsers;
  final bool isLoading;
  final ValueChanged<Map<String, dynamic>> onToggleUser;
  final String searchHint;
  final String emptyLabel;
  final Widget? headerBanner;

  const ContactPickerStep({
    super.key,
    required this.users,
    required this.selectedUserIds,
    required this.selectedUsers,
    required this.isLoading,
    required this.onToggleUser,
    this.searchHint = 'Search people...',
    this.emptyLabel = 'No contacts found',
    this.headerBanner,
  });

  @override
  State<ContactPickerStep> createState() => _ContactPickerStepState();
}

class _ContactPickerStepState extends State<ContactPickerStep> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final query = _searchQuery.toLowerCase();
    final filtered = widget.users.where((u) {
      if (query.isEmpty) return true;
      final name = (u['name'] as String? ?? '').toLowerCase();
      final username = (u['username'] as String? ?? '').toLowerCase();
      return name.contains(query) || username.contains(query);
    }).toList();

    return Column(
      children: [
        if (widget.headerBanner != null) widget.headerBanner!,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchController,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(color: colors.textPrimary, fontSize: 14),
            cursorColor: colors.questBlue,
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
            decoration: InputDecoration(
              hintText: widget.searchHint,
              hintStyle: TextStyle(color: colors.textMuted, fontSize: 13.5),
              prefixIcon: Icon(
                LucideIcons.search,
                color: colors.textMuted,
                size: 18,
              ),
              filled: true,
              fillColor: colors.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.questBlue, width: 1.2),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: widget.selectedUsers.isEmpty
              ? const SizedBox(width: double.infinity, height: 0)
              : Container(
                  height: 88,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.5),
                    border: Border(
                      bottom: BorderSide(color: colors.border.withValues(alpha: 0.6)),
                    ),
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.selectedUsers.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (context, index) {
                      final user = widget.selectedUsers[index];
                      final name = user['name'] as String? ?? 'User';
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onToggleUser(user);
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                AppAvatar(
                                  name: name,
                                  avatarUrl: user['avatar_url'] as String?,
                                  radius: 24,
                                ),
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: Container(
                                    padding: const EdgeInsets.all(2.5),
                                    decoration: BoxDecoration(
                                      color: colors.textMuted,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: colors.background,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: const Icon(
                                      LucideIcons.x,
                                      size: 10,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              width: 54,
                              child: Text(
                                name.split(' ').first,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: colors.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
        Expanded(
          child: widget.isLoading
              ? Center(
                  child: CircularProgressIndicator(color: colors.questBlue),
                )
              : filtered.isEmpty
                  ? Center(
                      child: Text(
                        widget.emptyLabel,
                        style: TextStyle(color: colors.textMuted, fontSize: 14),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 92),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => Divider(
                        color: colors.border.withValues(alpha: 0.45),
                        height: 1,
                        indent: 72,
                      ),
                      itemBuilder: (context, index) {
                        final user = filtered[index];
                        final id = user['id'] as String;
                        final isSelected = widget.selectedUserIds.contains(id);
                        final name = user['name'] as String? ?? 'User';
                        final username = user['username'] as String? ?? '';
                        final bio = user['bio'] as String?;

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 2,
                          ),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.onToggleUser(user);
                          },
                          leading: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              AppAvatar(
                                name: name,
                                avatarUrl: user['avatar_url'] as String?,
                                radius: 22,
                              ),
                              if (isSelected)
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: Container(
                                    padding: const EdgeInsets.all(2.5),
                                    decoration: BoxDecoration(
                                      color: colors.questBlue,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: colors.background,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: const Icon(
                                      LucideIcons.check,
                                      size: 11,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          title: Text(
                            name,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            (bio != null && bio.trim().isNotEmpty)
                                ? bio.trim()
                                : (username.isNotEmpty ? '@$username' : ''),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
