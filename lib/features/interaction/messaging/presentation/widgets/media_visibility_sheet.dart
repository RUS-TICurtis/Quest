import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Bottom sheet allowing per-chat override of Android Gallery media visibility.
class MediaVisibilitySheet extends ConsumerStatefulWidget {
  final String roomId;

  const MediaVisibilitySheet({super.key, required this.roomId});

  static Future<String?> show(BuildContext context, {required String roomId}) {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => MediaVisibilitySheet(roomId: roomId),
    );
  }

  @override
  ConsumerState<MediaVisibilitySheet> createState() =>
      _MediaVisibilitySheetState();
}

class _MediaVisibilitySheetState extends ConsumerState<MediaVisibilitySheet> {
  late String _selected;

  @override
  void initState() {
    super.initState();
    _selected = ref
        .read(localStorageServiceProvider)
        .getRoomMediaVisibility(widget.roomId);
  }

  Future<void> _select(String mode) async {
    HapticFeedback.selectionClick();
    setState(() => _selected = mode);
    await ref
        .read(localStorageServiceProvider)
        .setRoomMediaVisibility(widget.roomId, mode);
    if (mounted) Navigator.pop(context, mode);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final globalVisible =
        ref.read(localStorageServiceProvider).galleryMediaVisibility;
    final defaultSubtitle = globalVisible
        ? 'Follows global setting (Currently: Show in Gallery)'
        : 'Follows global setting (Currently: Private / Hidden)';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Media Visibility',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose whether newly downloaded photos and videos from this chat appear in your device Gallery.',
              style: TextStyle(color: colors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 14),
            _optionTile(
              context,
              value: 'default',
              icon: LucideIcons.slidersHorizontal,
              title: 'Default',
              subtitle: defaultSubtitle,
            ),
            _optionTile(
              context,
              value: 'show',
              icon: LucideIcons.eye,
              title: 'Show in Gallery',
              subtitle: 'Save incoming photos & videos to Quest Images / Video',
            ),
            _optionTile(
              context,
              value: 'hide',
              icon: LucideIcons.eyeOff,
              title: 'Hide from Gallery (Private)',
              subtitle: 'Keep media inside Private/ (.nomedia)',
            ),
          ],
        ),
      ),
    );
  }

  Widget _optionTile(
    BuildContext context, {
    required String value,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final colors = context.colors;
    final isSelected = _selected == value;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      leading: Icon(
        icon,
        color: isSelected ? colors.questBlue : colors.textMuted,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: colors.textPrimary,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: colors.textMuted, fontSize: 12),
      ),
      trailing: isSelected
          ? Icon(LucideIcons.check, color: colors.questBlue, size: 20)
          : null,
      onTap: () => _select(value),
    );
  }
}
