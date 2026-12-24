import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';

/// Debounced public handle availability checker prefixed with
/// [ChatLinkConfig.containerDomainPrefix] (`q.runners/`).
/// Supports auto-populated values from the container name and tappable
/// suggestion chips while staying fully editable.
class HandleAvailabilityField extends StatefulWidget {
  final TextEditingController controller;
  final Future<bool> Function(String handle) onCheckAvailability;
  final void Function({required bool isAvailable, required bool isChecking})
      onStatusChanged;
  final List<String> suggestions;
  final VoidCallback? onUserEdited;

  const HandleAvailabilityField({
    super.key,
    required this.controller,
    required this.onCheckAvailability,
    required this.onStatusChanged,
    this.suggestions = const [],
    this.onUserEdited,
  });

  @override
  State<HandleAvailabilityField> createState() =>
      _HandleAvailabilityFieldState();
}

class _HandleAvailabilityFieldState extends State<HandleAvailabilityField> {
  Timer? _debounce;
  bool _isChecking = false;
  bool? _isAvailable;
  String? _statusMessage;
  String _lastCheckedText = '';
  bool _hasUserInteracted = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerTextChanged);
    if (widget.controller.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scheduleCheck(widget.controller.text);
      });
    }
  }

  @override
  void didUpdateWidget(covariant HandleAvailabilityField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerTextChanged);
      widget.controller.addListener(_onControllerTextChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerTextChanged);
    _debounce?.cancel();
    super.dispose();
  }

  void _onControllerTextChanged() {
    final current = widget.controller.text;
    if (current == _lastCheckedText) return;
    _scheduleCheck(current);
  }

  void _scheduleCheck(String value) {
    _lastCheckedText = value;
    _debounce?.cancel();
    final cleaned = ChatLinkConfig.normalizeHandle(value);

    if (cleaned.isEmpty) {
      setState(() {
        _isChecking = false;
        _isAvailable = null;
        _statusMessage = null;
      });
      widget.onStatusChanged(isAvailable: false, isChecking: false);
      return;
    }

    if (!ChatLinkConfig.isValidHandle(cleaned)) {
      setState(() {
        _isChecking = false;
        _isAvailable = _hasUserInteracted ? false : null;
        _statusMessage = _hasUserInteracted
            ? 'Use 5–32 letters, numbers, or underscores.'
            : null;
      });
      widget.onStatusChanged(isAvailable: false, isChecking: false);
      return;
    }

    setState(() {
      _isChecking = true;
      _statusMessage = 'Checking availability...';
    });
    widget.onStatusChanged(isAvailable: false, isChecking: true);

    _debounce = Timer(const Duration(milliseconds: 450), () async {
      final available = await widget.onCheckAvailability(cleaned);
      if (!mounted) return;
      if (ChatLinkConfig.normalizeHandle(widget.controller.text) != cleaned) {
        return;
      }
      setState(() {
        _isChecking = false;
        _isAvailable = available;
        _statusMessage = available
            ? '${ChatLinkConfig.containerLink(cleaned)} is available'
            : 'Sorry, this handle is already taken.';
      });
      widget.onStatusChanged(isAvailable: available, isChecking: false);
    });
  }

  void _applySuggestion(String suggestion) {
    HapticFeedback.selectionClick();
    widget.onUserEdited?.call();
    widget.controller.value = TextEditingValue(
      text: suggestion,
      selection: TextSelection.collapsed(offset: suggestion.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final activeHandle = ChatLinkConfig.normalizeHandle(widget.controller.text);

    final Color helperColor = _isChecking
        ? colors.textMuted
        : (_isAvailable == true
            ? const Color(0xFF10B981)
            : (_isAvailable == false ? colors.crimson : colors.textMuted));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: widget.controller,
          onChanged: (_) {
            _hasUserInteracted = true;
            widget.onUserEdited?.call();
          },
          textCapitalization: TextCapitalization.none,
          autocorrect: false,
          style: TextStyle(color: colors.textPrimary, fontSize: 15),
          cursorColor: colors.questBlue,
          decoration: InputDecoration(
            prefixText: ChatLinkConfig.containerDomainPrefix,
            prefixStyle: TextStyle(
              color: colors.questBlue,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
            ),
            hintText: 'unique_handle',
            hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
            filled: true,
            fillColor: colors.surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            suffixIcon: SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: _isChecking
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.questBlue,
                        ),
                      )
                    : _isAvailable == true
                        ? const Icon(
                            LucideIcons.circleCheck,
                            color: Color(0xFF10B981),
                            size: 19,
                          )
                        : _isAvailable == false
                            ? Icon(
                                LucideIcons.circleAlert,
                                color: colors.crimson,
                                size: 19,
                              )
                            : null,
              ),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.questBlue, width: 1.3),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 18,
          child: _statusMessage == null
              ? Text(
                  'Anyone can find and join via this permanent link.',
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                )
              : Text(
                  _statusMessage!,
                  style: TextStyle(
                    color: helperColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
        ),
        if (widget.suggestions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: widget.suggestions.map((suggestion) {
              final isSelected = activeHandle == suggestion;
              return ActionChip(
                label: Text(
                  suggestion,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isSelected ? colors.questBlue : colors.textSecondary,
                  ),
                ),
                backgroundColor: isSelected
                    ? colors.questBlue.withValues(alpha: 0.14)
                    : colors.surface,
                side: BorderSide(
                  color: isSelected ? colors.questBlue : colors.border,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                visualDensity: VisualDensity.compact,
                onPressed: () => _applySuggestion(suggestion),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
