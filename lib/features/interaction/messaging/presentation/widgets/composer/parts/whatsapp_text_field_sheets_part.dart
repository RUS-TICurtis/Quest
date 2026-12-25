part of '../whatsapp_text_field.dart';

extension _WhatsAppTextFieldSheetsPart on _WhatsAppTextFieldState {
  Future<void> _showSendOptionsMenu(BuildContext context) async {
    if (widget.onSendSilently == null && widget.onSchedulePressed == null) {
      return;
    }
    HapticFeedback.mediumImpact();
    final renderBox = context.findRenderObject() as RenderBox?;
    final offset = renderBox?.localToGlobal(Offset.zero) ?? Offset.zero;
    final size = renderBox?.size ?? const Size(48, 48);

    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        offset.dx - 150,
        offset.dy - 110,
        offset.dx + size.width,
        offset.dy,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      items: [
        if (widget.onSendSilently != null)
          const PopupMenuItem<String>(
            value: 'silent',
            child: Row(
              children: [
                Icon(LucideIcons.bellOff, size: 17),
                SizedBox(width: 10),
                Text('Send Without Sound'),
              ],
            ),
          ),
        if (widget.onSchedulePressed != null)
          const PopupMenuItem<String>(
            value: 'schedule',
            child: Row(
              children: [
                Icon(LucideIcons.clock, size: 17),
                SizedBox(width: 10),
                Text('Schedule Message'),
              ],
            ),
          ),
      ],
    );

    if (choice == 'silent') {
      widget.onSendSilently?.call();
    } else if (choice == 'schedule') {
      widget.onSchedulePressed?.call();
    }
  }

  void _insertNewline() {
    final text = _controller.text;
    final selection = _controller.selection;
    final start = (selection.isValid ? selection.start : text.length).clamp(0, text.length);
    final end = (selection.isValid ? selection.end : text.length).clamp(0, text.length);
    final lo = start < end ? start : end;
    final hi = start < end ? end : start;
    final updated = text.replaceRange(lo, hi, '\n');
    _controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: lo + 1),
    );
    widget.onChanged?.call(updated);
  }

  bool get _isDesktopOrWeb =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  void _handleSend() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    if (widget.onSendTap != null) {
      if (widget.onSendTap is Function(String)) {
        widget.onSendTap(text);
      } else if (widget.onSendTap is Function()) {
        widget.onSendTap();
      }
    } else if (widget.onSend != null) {
      widget.onSend!();
    }
    
    _controller.clear();
  }

  bool get _isDesktopNative =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  Future<void> _pickImage(ImageSource source) async {
    try {
      final effectiveSource =
          _isDesktopNative && source == ImageSource.camera
              ? ImageSource.gallery
              : source;
      final ImagePicker picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: effectiveSource,
        imageQuality: 85,
      );
      if (file != null) {
        final pickedFile = File(file.path);
        
        // Trigger standard and direct attachment callbacks
        if (widget.onAttachmentTap != null) {
          widget.onAttachmentTap!([pickedFile]);
        }
        
        final config = widget.attachmentConfig;
        if (config != null) {
          if (source == ImageSource.camera && config.onCameraFilesPicked != null) {
            config.onCameraFilesPicked!([pickedFile]);
          } else if (source == ImageSource.gallery && config.onGalleryFilesPicked != null) {
            config.onGalleryFilesPicked!([pickedFile]);
          }
        }
      }
    } catch (e) {
      debugPrint('[WhatsAppTextField] Error picking image: $e');
    }
  }

  void _showAttachmentSheet(BuildContext context) {
    // If a custom attachment sheet logic is registered directly (like _showMediaPicker in chatScreen), use that!
    if (widget.onAttachmentPressed != null) {
      widget.onAttachmentPressed!();
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final config = widget.attachmentConfig ?? const AttachmentConfig();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 10,
              spreadRadius: 1,
            )
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[700] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              if (widget.attachmentIcons.isNotEmpty) ...[
                Wrap(
                  spacing: 20,
                  runSpacing: 20,
                  children: widget.attachmentIcons,
                ),
              ] else ...[
                Wrap(
                  spacing: 24,
                  runSpacing: 20,
                  alignment: WrapAlignment.center,
                  children: [
                    if (config.showCamera && !_isDesktopNative)
                      _buildSheetItem(
                        icon: LucideIcons.camera,
                        label: 'Camera',
                        color: Colors.pink,
                        onTap: () => _pickImage(ImageSource.camera),
                      ),
                    if (config.showGallery)
                      _buildSheetItem(
                        icon: LucideIcons.images,
                        label: 'Gallery',
                        color: Colors.purple,
                        onTap: () => _pickImage(ImageSource.gallery),
                      ),
                    if (config.showAudio)
                      _buildSheetItem(
                        icon: LucideIcons.headphones,
                        label: 'Audio',
                        color: Colors.orange,
                        onTap: () {
                          if (config.onAudioFilesPicked != null) {
                            config.onAudioFilesPicked!([]);
                          }
                        },
                      ),
                    if (config.showDoc)
                      _buildSheetItem(
                        icon: LucideIcons.fileText,
                        label: 'Document',
                        color: Colors.blue,
                        onTap: () {
                          if (config.onDocFilerPicked != null) {
                            config.onDocFilerPicked!([]);
                          }
                        },
                      ),
                    if (config.showContact)
                      _buildSheetItem(
                        icon: LucideIcons.user,
                        label: 'Contact',
                        color: Colors.teal,
                        onTap: () {
                          if (config.onContactPicked != null) {
                            config.onContactPicked!(null);
                          }
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSheetItem({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.2), width: 1.5),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
