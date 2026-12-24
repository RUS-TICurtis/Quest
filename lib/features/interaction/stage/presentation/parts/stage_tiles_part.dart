part of '../stage_screen.dart';

extension _StageTilesPart on _StageScreenState {
  Widget _buildSpeakerTile(StageSpeaker speaker) {
    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            // Speaking Pulse Ring
            if (speaker.isSpeaking)
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  return Container(
                    width: 78 + (_pulseController.value * 10),
                    height: 78 + (_pulseController.value * 10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: context.colors.emerald.withValues(
                          alpha: 0.8 - (_pulseController.value * 0.45),
                        ),
                        width: 2.5,
                      ),
                    ),
                  );
                },
              ),

            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: speaker.isSpeaking
                      ? context.colors.emerald
                      : context.colors.border,
                  width: speaker.isSpeaking ? 2.5 : 1,
                ),
                image: DecorationImage(
                  image: AppAvatar.cachedImageProvider(speaker.avatar),
                  fit: BoxFit.cover,
                ),
              ),
            ),

            // Live Audio Equalizer Wave Badge (when speaking)
            if (speaker.isSpeaking)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                  decoration: BoxDecoration(
                    color: context.colors.emerald,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: context.colors.emerald.withValues(alpha: 0.5),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedBuilder(
                        animation: _pulseController,
                        builder: (context, child) {
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(3, (barIndex) {
                              final barHeight =
                                  4.0 +
                                  (sin(
                                        (_pulseController.value * 2 * pi) +
                                            (barIndex * 1.5),
                                      ).abs() *
                                      8.0);
                              return Container(
                                margin: EdgeInsets.symmetric(horizontal: 0.8),
                                width: 2,
                                height: barHeight,
                                decoration: BoxDecoration(
                                  color: context.colors.background,
                                  borderRadius: BorderRadius.circular(1),
                                ),
                              );
                            }),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),

            // Mute / Archetype Badge
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                padding: EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: speaker.isMuted
                      ? context.colors.crimson
                      : context.colors.card,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.colors.surface, width: 1.5),
                ),
                child: Icon(
                  speaker.isMuted
                      ? LucideIcons.micOff
                      : QuestIcons.forArchetype(speaker.archetype),
                  color: context.colors.textPrimary,
                  size: 13,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 8),
        Text(
          speaker.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: context.colors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          speaker.role,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.colors.textMuted, fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildAudienceTile(StageParticipant listener) {
    return Column(
      children: [
        Stack(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundImage: AppAvatar.cachedImageProvider(listener.avatar),
            ),
            if (listener.hasHandRaised)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  padding: EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: context.colors.gold,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    LucideIcons.hand,
                    color: context.colors.background,
                    size: 10,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: 6),
        Text(
          listener.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.colors.textPrimary70, fontSize: 11),
        ),
      ],
    );
  }

  Widget _buildBottomControls(StageState state, StageNotifier notifier) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.colors.border)),
        boxShadow: [
          BoxShadow(
            color: context.colors.background.withValues(alpha: 0.4),
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Emoji quick bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: ['🔥', '🚀', '💡', '👏', '❤️'].map((emoji) {
              return GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  notifier.sendReaction(emoji);
                },
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.colors.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: context.colors.border),
                  ),
                  child: Text(emoji, style: TextStyle(fontSize: 18)),
                ),
              );
            }).toList(),
          ),
          SizedBox(height: 12),

          // Control buttons
          Row(
            children: [
              // Mute toggle
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: state.isMicMuted
                        ? context.colors.textPrimary70
                        : context.colors.emerald,
                    backgroundColor: state.isMicMuted
                        ? context.colors.card
                        : context.colors.emerald.withValues(alpha: 0.15),
                    side: BorderSide(
                      color: state.isMicMuted
                          ? context.colors.border
                          : context.colors.emerald,
                    ),
                    padding: EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Icon(
                    state.isMicMuted ? LucideIcons.micOff : LucideIcons.mic,
                    size: 20,
                  ),
                  label: Text(state.isMicMuted ? 'Muted' : 'Speaking'),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    final authState = ref.read(authProvider);
                    if (authState.accessLevel != AccessLevel.member) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text(
                            '🔒 Sign in to speak or raise your hand on Stage!',
                          ),
                          backgroundColor: context.colors.questBlue,
                          behavior: SnackBarBehavior.floating,
                          action: SnackBarAction(
                            label: 'Sign In',
                            textColor: Colors.white,
                            onPressed: () => context.push('/login'),
                          ),
                        ),
                      );
                      return;
                    }
                    HapticFeedback.mediumImpact();
                    notifier.toggleMic();
                  },
                ),
              ),
              SizedBox(width: 8),

              // Raise Hand toggle
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: state.isHandRaised
                        ? context.colors.background
                        : context.colors.textPrimary,
                    backgroundColor: state.isHandRaised
                        ? context.colors.gold
                        : context.colors.card,
                    side: BorderSide(
                      color: state.isHandRaised
                          ? context.colors.gold
                          : context.colors.border,
                    ),
                    padding: EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Icon(
                    LucideIcons.hand,
                    size: 18,
                    color: state.isHandRaised
                        ? context.colors.background
                        : context.colors.gold,
                  ),
                  label: Text(
                    state.isHandRaised ? 'Hand Raised' : 'Raise Hand',
                    style: TextStyle(
                      color: state.isHandRaised
                          ? context.colors.background
                          : context.colors.textPrimary,
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    final authState = ref.read(authProvider);
                    if (authState.accessLevel != AccessLevel.member) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text(
                            '🔒 Sign in to speak or raise your hand on Stage!',
                          ),
                          backgroundColor: context.colors.questBlue,
                          behavior: SnackBarBehavior.floating,
                          action: SnackBarAction(
                            label: 'Sign In',
                            textColor: Colors.white,
                            onPressed: () => context.push('/login'),
                          ),
                        ),
                      );
                      return;
                    }
                    HapticFeedback.selectionClick();
                    notifier.toggleHandRaise();
                  },
                ),
              ),
              SizedBox(width: 8),

              // Leave button
              IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: context.colors.crimson.withValues(
                    alpha: 0.15,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: context.colors.crimson),
                  ),
                ),
                icon: Icon(LucideIcons.phoneOff, color: context.colors.crimson),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/events');
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingReaction(StageReaction reaction) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(reaction.id),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 1800),
      builder: (context, value, child) {
        final screenHeight = MediaQuery.of(context).size.height;
        final screenWidth = MediaQuery.of(context).size.width;
        final bottomOffset = 120.0 + (value * (screenHeight * 0.52));
        final horizontalSway = sin(value * pi * 3) * 24.0;
        final leftOffset = (screenWidth * reaction.xOffset) + horizontalSway;
        final opacity = (1.0 - value).clamp(0.0, 1.0);

        return Positioned(
          bottom: bottomOffset,
          left: leftOffset,
          child: Opacity(
            opacity: opacity,
            child: Transform.rotate(
              angle: sin(value * pi * 2) * 0.25,
              child: Transform.scale(
                scale: 0.85 + (value * 0.5),
                child: Text(reaction.emoji, style: TextStyle(fontSize: 32)),
              ),
            ),
          ),
        );
      },
    );
  }
}
