import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Admin modal bottom sheet to edit a Group or Channel's name, description/bio,
/// handle, and avatar photo.
class EditRoomDetailsSheet extends StatefulWidget {
  final String initialName;
  final String? initialDescription;
  final String? initialHandle;
  final String? avatarUrl;
  final bool isChannel;
  final Future<void> Function() onChangePhoto;
  final Future<bool> Function({
    required String name,
    required String description,
    String? handle,
  }) onSave;

  const EditRoomDetailsSheet({
    super.key,
    required this.initialName,
    this.initialDescription,
    this.initialHandle,
    this.avatarUrl,
    required this.isChannel,
    required this.onChangePhoto,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    required String initialName,
    String? initialDescription,
    String? initialHandle,
    String? avatarUrl,
    required bool isChannel,
    required Future<void> Function() onChangePhoto,
    required Future<bool> Function({
      required String name,
      required String description,
      String? handle,
    }) onSave,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => EditRoomDetailsSheet(
        initialName: initialName,
        initialDescription: initialDescription,
        initialHandle: initialHandle,
        avatarUrl: avatarUrl,
        isChannel: isChannel,
        onChangePhoto: onChangePhoto,
        onSave: onSave,
      ),
    );
  }

  @override
  State<EditRoomDetailsSheet> createState() => _EditRoomDetailsSheetState();
}

class _EditRoomDetailsSheetState extends State<EditRoomDetailsSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _handleController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _descController = TextEditingController(text: widget.initialDescription ?? '');
    _handleController = TextEditingController(
      text: (widget.initialHandle ?? '').replaceFirst('@', ''),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _handleController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name cannot be empty.')),
      );
      return;
    }
    setState(() => _isSaving = true);
    HapticFeedback.mediumImpact();
    final rawHandle = _handleController.text.trim().replaceFirst('@', '');
    final ok = await widget.onSave(
      name: name,
      description: _descController.text.trim(),
      handle: rawHandle.isNotEmpty ? rawHandle.toLowerCase() : null,
    );
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (ok) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final kind = widget.isChannel ? 'Channel' : 'Group';

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, bottomInset + 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Edit $kind Details',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(LucideIcons.x, size: 19, color: colors.textMuted),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: GestureDetector(
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    await widget.onChangePhoto();
                  },
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      AppAvatar(
                        name: widget.initialName,
                        avatarUrl: widget.avatarUrl,
                        radius: 38,
                        fontSize: 24,
                      ),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: colors.questBlue,
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.surface, width: 2),
                        ),
                        child: const Icon(
                          LucideIcons.camera,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  onPressed: widget.onChangePhoto,
                  child: Text(
                    'Change Photo',
                    style: TextStyle(
                      color: colors.questBlue,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                style: TextStyle(color: colors.textPrimary, fontSize: 14.5),
                decoration: InputDecoration(
                  labelText: '$kind Name',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descController,
                maxLines: 4,
                minLines: 2,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: colors.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Description / Bio',
                  hintText: 'What is this ${kind.toLowerCase()} about?',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _handleController,
                textCapitalization: TextCapitalization.none,
                autocorrect: false,
                style: TextStyle(color: colors.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Public handle (optional)',
                  prefixText: '@',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 44,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.questBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isSaving ? null : _submit,
                  child: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Save Changes',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
