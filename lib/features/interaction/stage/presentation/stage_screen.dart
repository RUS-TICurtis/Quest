import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/audio/stage_audio_service.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/data/active_call_state.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_ambient_backdrop.dart';
import 'package:quest/features/interaction/stage/data/stage_provider.dart';
import 'package:quest/features/interaction/stage/data/stage_repository.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/stage_audience_tile.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/stage_control_dock.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/stage_moderation_sheet.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/stage_raised_hands_sheet.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/stage_speaker_tile.dart';

/// Atmospheric Ambient Glow + Warm Satin Glass Live Stage & Voice Channel Screen.
///
/// Features:
/// - Adaptive speaker/audience grid via [LayoutBuilder]
/// - Host / Co-Host Raised-Hand Queue & server-enforced Moderation sheets
/// - Minimize to persistent [ActiveRoomMiniBar] without dropping audio
/// - Focus-safe desktop shortcuts: `M` (mute), `Space` (push-to-talk), `Esc` (minimize)
class StageScreen extends ConsumerStatefulWidget {
  final String stageId;
  const StageScreen({super.key, required this.stageId});

  @override
  ConsumerState<StageScreen> createState() => _StageScreenState();
}

class _StageScreenState extends ConsumerState<StageScreen> {
  static const IconData _chevronDownIcon = LucideIcons.chevronDown;
  static const IconData _handIcon = LucideIcons.hand;
  static const IconData _moreIcon = LucideIcons.ellipsisVertical;
  static const IconData _radioIcon = LucideIcons.radio;

  final FocusNode _shortcutFocus = FocusNode(debugLabel: 'stage_shortcuts');

  @override
  void dispose() {
    _shortcutFocus.dispose();
    super.dispose();
  }

  bool _isTextInputFocused() {
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (_isTextInputFocused()) return KeyEventResult.ignored;
    final notifier = ref.read(stageProvider(widget.stageId).notifier);

    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.keyM) {
        notifier.toggleMic();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        _minimize();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.space) {
        notifier.setPushToTalk(true);
        return KeyEventResult.handled;
      }
    } else if (event is KeyUpEvent) {
      if (event.logicalKey == LogicalKeyboardKey.space) {
        notifier.setPushToTalk(false);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _minimize() {
    HapticFeedback.selectionClick();
    ref.read(stageProvider(widget.stageId).notifier).setMinimized(true);
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _leave() async {
    await ref.read(stageProvider(widget.stageId).notifier).leaveStage();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _endStage() async {
    await ref.read(stageProvider(widget.stageId).notifier).endStage();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  int _columnsFor(double width, {required bool isSpeakers}) {
    if (width < 360) return isSpeakers ? 2 : 3;
    if (width < 680) return isSpeakers ? 3 : 4;
    if (width < 1100) return isSpeakers ? 4 : 6;
    return isSpeakers ? 6 : 8;
  }

  @override
  Widget build(BuildContext context) {
    final asyncStage = ref.watch(stageProvider(widget.stageId));
    final audioService = ref.watch(stageAudioServiceProvider);

    return Focus(
      focusNode: _shortcutFocus,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: const Color(0xFF070B16),
        body: asyncStage.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: AppColors.emerald),
          ),
          error: (err, _) => SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      _radioIcon,
                      size: 40,
                      color: AppColors.coral,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Could not join this room',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      err.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/home');
                        }
                      },
                      child: const Text('Go Back'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          data: (stage) {
            if (stage.isKicked) {
              return SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Removed from stage',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _leave,
                          child: const Text('Return'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            final hostAvatar =
                stage.speakers.isNotEmpty ? stage.speakers.first.avatar : null;
            final notifier = ref.read(stageProvider(widget.stageId).notifier);
            final raisedCount = stage.raisedHands.length;

            return CallAmbientBackdrop(
              avatarUrl: hostAvatar,
              phase: stage.isHostReconnecting
                  ? CallPhase.reconnecting
                  : CallPhase.connected,
              isPeerSpeaking: stage.hasActiveSpeaker,
              child: SafeArea(
                child: Column(
                  children: [
                    // Overflow-safe top bar
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: _minimize,
                            tooltip: 'Minimize',
                            icon: const Icon(
                              _chevronDownIcon,
                              color: Colors.white,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stage.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        stage.communityName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white
                                              .withValues(alpha: 0.72),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      ' · ${stage.participantCount}',
                                      style: TextStyle(
                                        color: Colors.white
                                            .withValues(alpha: 0.72),
                                        fontSize: 12,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (stage.canLocalModerate)
                            IconButton(
                              onPressed: () {
                                StageRaisedHandsSheet.show(
                                  context,
                                  raisedHands: stage.raisedHands,
                                  onInvite: notifier.promoteToSpeaker,
                                  onDismiss: (uid) => ref
                                      .read(stageRepositoryProvider)
                                      .setHandRaised(stage.stageId, uid, false),
                                );
                              },
                              tooltip: 'Raised hands',
                              icon: Badge(
                                isLabelVisible: raisedCount > 0,
                                label: Text(
                                  '$raisedCount',
                                  style: const TextStyle(
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                backgroundColor: AppColors.amber,
                                child: const Icon(
                                  _handIcon,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          if (stage.localRole == StageRole.host)
                            PopupMenuButton<String>(
                              icon: const Icon(_moreIcon, color: Colors.white),
                              onSelected: (v) {
                                if (v == 'end') _endStage();
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'end',
                                  child: Text('End Stage for Everyone'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    if (stage.isHostReconnecting)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 16,
                        ),
                        color: AppColors.amber.withValues(alpha: 0.22),
                        child: const Text(
                          'Host reconnecting…',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.amber,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (stage.topic.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                        child: Text(
                          stage.topic,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 13,
                          ),
                        ),
                      ),
                    // Adaptive speaker & audience grid
                    Expanded(
                      child: Stack(
                        children: [
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final spCols = _columnsFor(
                                constraints.maxWidth,
                                isSpeakers: true,
                              );
                              final audCols = _columnsFor(
                                constraints.maxWidth,
                                isSpeakers: false,
                              );
                              return ListView(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 16, 20),
                                children: [
                                  Text(
                                    'Speakers',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.7),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  GridView.builder(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: spCols,
                                      childAspectRatio: 0.80,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 8,
                                    ),
                                    itemCount: stage.speakers.length,
                                    itemBuilder: (ctx, i) {
                                      final sp = stage.speakers[i];
                                      final canMod = stage.canLocalModerate &&
                                          sp.stageRole != StageRole.host;
                                      return StageSpeakerTile(
                                        speaker: sp,
                                        canModerate: canMod,
                                        onTap: !canMod
                                            ? null
                                            : () => StageModerationSheet.show(
                                                  ctx,
                                                  displayName: sp.name,
                                                  isSpeaker: true,
                                                  isCoHost: sp.stageRole ==
                                                      StageRole.coHost,
                                                  onMakeCoHost: () =>
                                                      notifier.makeCoHost(sp.id),
                                                  onMute: () => notifier
                                                      .muteParticipant(sp.id),
                                                  onDemote: () => notifier
                                                      .demoteToListener(sp.id),
                                                  onKick: () => notifier
                                                      .kickParticipant(sp.id),
                                                ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 20),
                                  if (stage.audience.isNotEmpty) ...[
                                    Text(
                                      'Audience · ${stage.audience.length}',
                                      style: TextStyle(
                                        color: Colors.white
                                            .withValues(alpha: 0.7),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.4,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    GridView.builder(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: audCols,
                                        childAspectRatio: 0.84,
                                        crossAxisSpacing: 8,
                                        mainAxisSpacing: 8,
                                      ),
                                      itemCount: stage.audience.length,
                                      itemBuilder: (ctx, i) {
                                        final p = stage.audience[i];
                                        return StageAudienceTile(
                                          participant: p,
                                          onTap: !stage.canLocalModerate
                                              ? null
                                              : () => StageModerationSheet.show(
                                                    ctx,
                                                    displayName: p.name,
                                                    isSpeaker: false,
                                                    onPromote: () => notifier
                                                        .promoteToSpeaker(p.id),
                                                    onMakeCoHost: () => notifier
                                                        .makeCoHost(p.id),
                                                    onKick: () => notifier
                                                        .kickParticipant(p.id),
                                                  ),
                                        );
                                      },
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                          // Floating reactions overlay
                          IgnorePointer(
                            child: Stack(
                              children: stage.activeReactions.map((r) {
                                return Align(
                                  alignment: Alignment(
                                    (r.xOffset * 2) - 1,
                                    0.72,
                                  ),
                                  child: Text(
                                    r.emoji,
                                    style: const TextStyle(fontSize: 28),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    StageControlDock(
                      canSpeak: stage.canLocalSpeak,
                      isMuted: stage.isMicMuted,
                      isHandRaised: stage.isHandRaised,
                      room: audioService.room,
                      activeRoute: audioService.activeAudioRoute,
                      onToggleMic: notifier.toggleMic,
                      onToggleHand: notifier.toggleHandRaise,
                      onReaction: notifier.sendReaction,
                      onSelectRoute: notifier.setAudioRoute,
                      onLeave: _leave,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
