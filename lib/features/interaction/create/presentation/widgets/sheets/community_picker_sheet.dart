import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/society/communities/data/communities_provider.dart';

class CommunityPickerSheet {
  static void show({
    required BuildContext context,
    required List<Community> communities,
    required Community? selectedCommunity,
    required ValueChanged<Community?> onSelectCommunity,
  }) {
    HapticFeedback.lightImpact();

    showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final filtered = communities.where((c) {
              final q = query.toLowerCase();
              return c.name.toLowerCase().contains(q) ||
                  c.description.toLowerCase().contains(q) ||
                  c.category.toLowerCase().contains(q);
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.65,
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Select Community',
                          style: TextStyle(
                            color: context.colors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (selectedCommunity != null)
                          TextButton(
                            onPressed: () {
                              onSelectCommunity(null);
                              Navigator.pop(context);
                            },
                            child: Text(
                              'Clear',
                              style: TextStyle(color: context.colors.crimson),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: TextField(
                      textCapitalization: TextCapitalization.sentences,
                      style: TextStyle(color: context.colors.textPrimary),
                      onChanged: (val) => setSheetState(() => query = val),
                      decoration: InputDecoration(
                        hintText: 'Search communities…',
                        hintStyle: TextStyle(color: context.colors.textMuted),
                        prefixIcon: Icon(
                          LucideIcons.search,
                          color: context.colors.textMuted,
                        ),
                        filled: true,
                        fillColor: context.colors.card,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              'No matching communities found.',
                              style: TextStyle(color: context.colors.textMuted),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => Divider(
                              color: context.colors.border.withValues(alpha: 0.5),
                              height: 1,
                            ),
                            itemBuilder: (context, index) {
                              final comm = filtered[index];
                              final isSelected = selectedCommunity?.id == comm.id;
                              return ListTile(
                                leading: CircleAvatar(
                                  radius: 20,
                                  backgroundColor: comm.accentColor
                                      .withValues(alpha: 0.2),
                                  child: Icon(
                                    comm.icon,
                                    color: comm.accentColor,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  comm.name,
                                  style: TextStyle(
                                    color: context.colors.textPrimary,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                                subtitle: Text(
                                  '${comm.memberCount} members • ${comm.category}',
                                  style: TextStyle(
                                    color: context.colors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: isSelected
                                    ? Icon(
                                        LucideIcons.circleCheck,
                                        color: context.colors.questBlue,
                                      )
                                    : null,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  onSelectCommunity(comm);
                                  Navigator.pop(context);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
