import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/intelligence/cortex/domain/cortex_coaching_style.dart';

/// Dedicated profile and coaching preferences screen for Cortex AI Guide.
class CortexProfileScreen extends ConsumerStatefulWidget {
  final bool fromChat;

  const CortexProfileScreen({super.key, this.fromChat = false});

  @override
  ConsumerState<CortexProfileScreen> createState() =>
      _CortexProfileScreenState();
}

class _CortexProfileScreenState extends ConsumerState<CortexProfileScreen> {
  late CortexCoachingStyle _selectedStyle;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(localStorageServiceProvider).getCortexCoachingStyle();
    _selectedStyle = CortexCoachingStyle.fromId(saved);
  }

  Future<void> _selectStyle(CortexCoachingStyle style) async {
    if (_selectedStyle == style) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedStyle = style);
    await ref.read(localStorageServiceProvider).setCortexCoachingStyle(style.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Coaching style set to ${style.label}')),
    );
  }

  Future<void> _confirmClearMemory() async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'Clear Cortex Memory?',
          style: TextStyle(color: colors.textPrimary),
        ),
        content: Text(
          'This clears your local conversation history with Cortex and resets the welcome prompt.',
          style: TextStyle(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colors.crimson),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      HapticFeedback.heavyImpact();
      await ref.read(chatProvider.notifier).clearHistory('ai_coach');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cortex conversation reset')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Cortex Profile',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: () {
            HapticFeedback.lightImpact();
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/connect/ai_coach');
            }
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _buildIdentityCard(colors),
          const SizedBox(height: 20),
          _buildSectionLabel(colors, 'COACHING STYLE'),
          const SizedBox(height: 8),
          _buildStyleSelector(colors),
          const SizedBox(height: 20),
          _buildSectionLabel(colors, 'CAPABILITIES'),
          const SizedBox(height: 8),
          _buildCapabilitiesCard(colors),
          const SizedBox(height: 20),
          _buildSectionLabel(colors, 'QUICK ACTIONS'),
          const SizedBox(height: 8),
          _buildActionsCard(colors),
        ],
      ),
    );
  }

  Widget _buildIdentityCard(AppColorsExtension colors) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: colors.questBlue.withValues(alpha: 0.16),
                child: Icon(
                  LucideIcons.sparkles,
                  color: colors.questBlue,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Cortex AI Guide',
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          LucideIcons.badgeCheck,
                          color: colors.questBlue,
                          size: 16,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Personal Execution Coach • Quest AI',
                      style: TextStyle(color: colors.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Your dedicated coach for turning ambitions into structured Quests, building consistent daily streaks, and clearing execution blockers.',
            style: TextStyle(
              color: colors.textPrimary70,
              fontSize: 14,
              height: 1.45,
            ),
          ),
          if (!widget.fromChat) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.questBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(LucideIcons.messageCircle, size: 18),
                label: const Text(
                  'Message Cortex',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  context.push('/connect/ai_coach');
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStyleSelector(AppColorsExtension colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          for (int i = 0; i < CortexCoachingStyle.values.length; i++) ...[
            if (i > 0) Divider(height: 1, color: colors.border),
            _buildStyleTile(colors, CortexCoachingStyle.values[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildStyleTile(
    AppColorsExtension colors,
    CortexCoachingStyle style,
  ) {
    final isSelected = style == _selectedStyle;
    return ListTile(
      onTap: () => _selectStyle(style),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Icon(
        isSelected ? LucideIcons.circleCheck : LucideIcons.circle,
        color: isSelected ? colors.questBlue : colors.textMuted,
        size: 20,
      ),
      title: Text(
        style.label,
        style: TextStyle(
          color: colors.textPrimary,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
          fontSize: 14,
        ),
      ),
      subtitle: Text(
        style.description,
        style: TextStyle(color: colors.textMuted, fontSize: 12),
      ),
    );
  }

  Widget _buildCapabilitiesCard(AppColorsExtension colors) {
    const items = [
      (LucideIcons.target, 'Quest & milestone breakdown'),
      (LucideIcons.flame, 'Daily habit & streak coaching'),
      (LucideIcons.compass, 'Priority triage & focus sprints'),
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              children: [
                Icon(items[i].$1, size: 16, color: colors.questBlue),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    items[i].$2,
                    style: TextStyle(
                      color: colors.textPrimary70,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionsCard(AppColorsExtension colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          if (widget.fromChat) ...[
            ListTile(
              leading: Icon(LucideIcons.search, color: colors.questBlue, size: 20),
              title: Text(
                'Search in Chat',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              onTap: () {
                HapticFeedback.lightImpact();
                context.pop('search');
              },
            ),
            Divider(height: 1, color: colors.border),
          ],
          ListTile(
            leading: Icon(LucideIcons.trash2, color: colors.crimson, size: 20),
            title: Text(
              'Clear Conversation Memory',
              style: TextStyle(
                color: colors.crimson,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            onTap: _confirmClearMemory,
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(AppColorsExtension colors, String text) {
    return Text(
      text,
      style: TextStyle(
        color: colors.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}
