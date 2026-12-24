import 'package:quest/core/widgets/app_avatar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/audio/stage_audio_service.dart';
import 'package:quest/core/theme/quest_icons.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/interaction/stage/data/stage_provider.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

part 'parts/stage_tiles_part.dart';

class StageScreen extends ConsumerStatefulWidget {
  final String stageId;

  const StageScreen({super.key, required this.stageId});

  @override
  ConsumerState<StageScreen> createState() => _StageScreenState();
}

class _StageScreenState extends ConsumerState<StageScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stageStateAsync = ref.watch(stageProvider(widget.stageId));
    final stageState = stageStateAsync.value;
    final stageNotifier = ref.read(stageProvider(widget.stageId).notifier);

    if (stageState == null) {
      return Scaffold(
        backgroundColor: context.colors.background,
        body: Center(
          child: stageStateAsync.hasError
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.circleAlert,
                        color: context.colors.crimson, size: 42),
                    const SizedBox(height: 12),
                    Text(
                      'Could not load stage room',
                      style: TextStyle(color: context.colors.textPrimary),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () =>
                          ref.invalidate(stageProvider(widget.stageId)),
                      child: const Text('Retry'),
                    ),
                  ],
                )
              : CircularProgressIndicator(color: context.colors.questBlue),
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.background,
      body: Stack(
        children: [
          // Background Gradient Mesh
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.6),
                  radius: 1.2,
                  colors: [
                    context.colors.auroraPurple.withValues(alpha: 0.25),
                    context.colors.background,
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Top Navigation Bar
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Minimize',
                        icon: Icon(
                          LucideIcons.chevronDown,
                          color: context.colors.textPrimary,
                          size: 28,
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/events');
                          }
                        },
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: context.colors.crimson.withValues(
                                      alpha: 0.2,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: context.colors.crimson.withValues(
                                        alpha: 0.5,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AnimatedBuilder(
                                        animation: _pulseController,
                                        builder: (context, child) {
                                          return Container(
                                            width: 7,
                                            height: 7,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: context.colors.crimson
                                                  .withValues(
                                                    alpha:
                                                        0.5 +
                                                        (_pulseController
                                                                .value *
                                                            0.5),
                                                  ),
                                            ),
                                          );
                                        },
                                      ),
                                      SizedBox(width: 5),
                                      Text(
                                        'LIVE STAGE',
                                        style: TextStyle(
                                          color: context.colors.crimson,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                StreamBuilder<AudioConnectionState>(
                                  stream: ref
                                      .watch(stageAudioServiceProvider)
                                      .connectionStateStream,
                                  initialData: ref
                                      .watch(stageAudioServiceProvider)
                                      .connectionState,
                                  builder: (context, snapshot) {
                                    final conn = snapshot.data ??
                                        AudioConnectionState.connected;
                                    if (conn ==
                                        AudioConnectionState.reconnecting) {
                                      return Container(
                                        margin: const EdgeInsets.only(left: 6),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.withValues(
                                            alpha: 0.2,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          border: Border.all(
                                            color: Colors.amber.withValues(
                                              alpha: 0.5,
                                            ),
                                          ),
                                        ),
                                        child: const Text(
                                          'RECONNECTING',
                                          style: TextStyle(
                                            color: Colors.amber,
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      );
                                    }
                                    return const SizedBox.shrink();
                                  },
                                ),
                                SizedBox(width: 8),
                                Text(
                                  stageState.communityName,
                                  style: TextStyle(
                                    color: context.colors.textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 2),
                            Text(
                              stageState.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.colors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.card,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: context.colors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.users,
                              color: context.colors.questBlue,
                              size: 16,
                            ),
                            SizedBox(width: 6),
                            Text(
                              '${stageState.speakers.length + stageState.audience.length}',
                              style: TextStyle(
                                color: context.colors.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Share',
                        icon: Icon(
                          LucideIcons.share2,
                          color: context.colors.textPrimary,
                          size: 20,
                        ),
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          await Clipboard.setData(
                            ClipboardData(
                              text: 'https://qwst.run/stage/${widget.stageId}',
                            ),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text(
                                '📋 Stage link copied to clipboard!',
                              ),
                              backgroundColor: context.colors.emerald,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                Divider(color: context.colors.border, height: 1),

                // Main Stage Area
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    children: [
                      // Topic Card
                      Container(
                        padding: EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: context.colors.card.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: context.colors.border),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.sparkles,
                              color: context.colors.gold,
                              size: 20,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                stageState.topic,
                                style: TextStyle(
                                  color: context.colors.textPrimary70,
                                  fontSize: 13,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 24),

                      // Speakers Section
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'SPEAKERS ON STAGE',
                            style: TextStyle(
                              color: context.colors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                            ),
                          ),
                          Text(
                            '${stageState.speakers.length}',
                            style: TextStyle(
                              color: context.colors.questBlue,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 14),

                      GridView.builder(
                        shrinkWrap: true,
                        physics: NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          childAspectRatio: 0.75,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: stageState.speakers.length,
                        itemBuilder: (context, index) {
                          final speaker = stageState.speakers[index];
                          return _buildSpeakerTile(speaker);
                        },
                      ),
                      SizedBox(height: 32),

                      // Audience & Raised Hands
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'AUDIENCE & LISTENERS',
                            style: TextStyle(
                              color: context.colors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                            ),
                          ),
                          Text(
                            '${stageState.audience.length}',
                            style: TextStyle(
                              color: context.colors.textPrimary54,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 14),

                      GridView.builder(
                        shrinkWrap: true,
                        physics: NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          childAspectRatio: 0.85,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                        itemCount: stageState.audience.length,
                        itemBuilder: (context, index) {
                          final listener = stageState.audience[index];
                          return _buildAudienceTile(listener);
                        },
                      ),
                      SizedBox(height: 80),
                    ],
                  ),
                ),

                // Bottom Stage Controls
                _buildBottomControls(stageState, stageNotifier),
              ],
            ),
          ),

          // Floating Reactions Overlay
          ...stageState.activeReactions.map(
            (reaction) => _buildFloatingReaction(reaction),
          ),
        ],
      ),
    );
  }

}
