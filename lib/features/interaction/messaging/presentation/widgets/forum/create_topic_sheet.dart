import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Modal bottom sheet to create a new forum topic inside a `forum` room.
class CreateTopicSheet extends StatefulWidget {
  final String roomId;
  final VoidCallback onCreated;

  const CreateTopicSheet({
    super.key,
    required this.roomId,
    required this.onCreated,
  });

  @override
  State<CreateTopicSheet> createState() => _CreateTopicSheetState();
}

class _CreateTopicSheetState extends State<CreateTopicSheet> {
  final _titleController = TextEditingController();
  bool _isSaving = false;
  int _selectedColor = 0xFF2563EB;
  String _selectedEmoji = '#';

  static const _colors = [
    0xFF2563EB,
    0xFF10B981,
    0xFFF59E0B,
    0xFF8B5CF6,
    0xFFEC4899,
    0xFFEF4444,
  ];

  static const _emojis = ['#', '💡', '🔥', '📢', '🎯', '❓'];

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);
    try {
      await Supabase.instance.client.from('chat_topics').insert({
        'room_id': widget.roomId,
        'creator_id': Supabase.instance.client.auth.currentUser?.id,
        'title': title,
        'icon_color': _selectedColor,
        'icon_emoji': _selectedEmoji,
      });
      widget.onCreated();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create topic: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'New Topic',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              maxLength: 100,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(color: colors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Topic title',
                hintStyle: TextStyle(color: colors.textMuted),
                filled: true,
                fillColor: colors.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: colors.border),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              children: _emojis.map((emoji) {
                final selected = emoji == _selectedEmoji;
                return ChoiceChip(
                  label: Text(emoji),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedEmoji = emoji),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Row(
              children: _colors.map((hex) {
                final selected = hex == _selectedColor;
                return GestureDetector(
                  onTap: () => setState(() => _selectedColor = hex),
                  child: Container(
                    margin: const EdgeInsets.only(right: 10),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Color(hex),
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(color: colors.textPrimary, width: 2.5)
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.questBlue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _isSaving ? null : _create,
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Create Topic',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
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
