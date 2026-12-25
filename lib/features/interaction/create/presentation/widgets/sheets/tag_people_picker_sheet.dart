import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Static helper shown from [ShareExperienceScreen._showTagPeoplePicker].
class TagPeoplePickerSheet {
  static void show({
    required BuildContext context,
    required List<String> taggedUsers,
    required VoidCallback onChanged,
  }) {
    HapticFeedback.lightImpact();
    final textController = TextEditingController();

    showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                top: 16,
                left: 16,
                right: 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.colors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Tag People',
                    style: TextStyle(
                      color: context.colors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Tag chips display
                  if (taggedUsers.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: taggedUsers.map((tag) {
                        return Chip(
                          label: Text('@$tag'),
                          backgroundColor: context.colors.questBlue
                              .withValues(alpha: 0.15),
                          labelStyle: TextStyle(
                            color: context.colors.questBlue,
                            fontWeight: FontWeight.bold,
                          ),
                          deleteIcon: const Icon(LucideIcons.x, size: 16),
                          onDeleted: () {
                            setSheetState(() {
                              taggedUsers.remove(tag);
                            });
                            onChanged();
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Search field for finding friends/clan/guild members
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: TextField(
                      controller: textController,
                      textCapitalization: TextCapitalization.none,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: TextStyle(color: context.colors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Enter username (e.g. jules)',
                        hintStyle:
                            TextStyle(color: context.colors.textMuted),
                        prefixText: '@',
                        prefixStyle:
                            TextStyle(color: context.colors.questBlue),
                        filled: true,
                        fillColor: context.colors.card,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (val) {
                        final trimmed =
                            val.trim().replaceAll('@', '').toLowerCase();
                        if (trimmed.isNotEmpty &&
                            !taggedUsers.contains(trimmed)) {
                          setSheetState(() {
                            taggedUsers.add(trimmed);
                            textController.clear();
                          });
                          onChanged();
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Add user field
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          textCapitalization: TextCapitalization.none,
                          autocorrect: false,
                          enableSuggestions: false,
                          controller: textController,
                          style: TextStyle(color: context.colors.textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Enter username (e.g. jules)',
                            hintStyle:
                                TextStyle(color: context.colors.textMuted),
                            prefixText: '@',
                            prefixStyle:
                                TextStyle(color: context.colors.questBlue),
                            filled: true,
                            fillColor: context.colors.card,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onSubmitted: (val) {
                            final trimmed =
                                val.trim().replaceAll('@', '').toLowerCase();
                            if (trimmed.isNotEmpty &&
                                !taggedUsers.contains(trimmed)) {
                              setSheetState(() {
                                taggedUsers.add(trimmed);
                                textController.clear();
                              });
                              onChanged();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Add',
                        style: IconButton.styleFrom(
                          backgroundColor: context.colors.questBlue,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(LucideIcons.plus),
                        onPressed: () {
                          final trimmed = textController.text
                              .trim()
                              .replaceAll('@', '')
                              .toLowerCase();
                          if (trimmed.isNotEmpty &&
                              !taggedUsers.contains(trimmed)) {
                            setSheetState(() {
                              taggedUsers.add(trimmed);
                              textController.clear();
                            });
                            onChanged();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.questBlue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      }).whenComplete(textController.dispose);
  }
}