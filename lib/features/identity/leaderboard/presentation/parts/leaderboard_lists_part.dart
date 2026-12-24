part of '../leaderboard_screen.dart';

extension _LeaderboardListsPart on LeaderboardScreen {
  Widget _buildMemberTile(BuildContext context, LeaderboardEntry entry) {
    return Container(
      margin: EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: entry.isCurrentUser
            ? context.colors.questBlue.withValues(alpha: 0.15)
            : context.colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: entry.isCurrentUser
              ? context.colors.questBlue
              : context.colors.border,
          width: entry.isCurrentUser ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          context.push('/profile/${entry.id}');
        },
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.surface,
                border: Border.all(color: context.colors.border),
              ),
              alignment: Alignment.center,
              child: Text(
                '#${entry.rank}',
                style: TextStyle(
                  color: context.colors.textPrimary70,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            SizedBox(width: 12),
            CircleAvatar(
              radius: 20,
              backgroundImage: AppAvatar.cachedImageProvider(entry.avatar),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        entry.name,
                        style: TextStyle(
                          color: entry.isCurrentUser
                              ? context.colors.questBlue
                              : context.colors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (entry.isCurrentUser) ...[
                        SizedBox(width: 6),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: context.colors.questBlue,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'YOU',
                            style: TextStyle(
                              color: context.colors.textPrimary,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        QuestIcons.forArchetype(entry.archetype),
                        size: 12,
                        color: context.colors.textMuted,
                      ),
                      SizedBox(width: 4),
                      Text(
                        entry.archetype,
                        style: TextStyle(
                          color: context.colors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        '•',
                        style: TextStyle(
                          color: context.colors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(
                        LucideIcons.flame,
                        size: 12,
                        color: context.colors.gold,
                      ),
                      SizedBox(width: 2),
                      Text(
                        '${entry.streakDays}d streak',
                        style: TextStyle(
                          color: context.colors.gold,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${entry.xpThisWeek} XP',
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'this week',
                  style: TextStyle(
                    color: context.colors.textMuted,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuildsLeaderboard(BuildContext context, LeaderboardState state) {
    return ListView.builder(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: state.guilds.length,
      itemBuilder: (context, index) {
        final guild = state.guilds[index];
        final rankColors = [
          context.colors.gold,
          Color(0xFFE2E8F0),
          Color(0xFFCD7F32),
        ];
        final color = index < 3 ? rankColors[index] : context.colors.border;

        return Container(
          margin: EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: context.colors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: color.withValues(alpha: 0.6),
              width: index < 3 ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Container(
                height: 80,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                  image: DecorationImage(
                    image: AppAvatar.cachedImageProvider(guild.bannerUrl),
                    fit: BoxFit.cover,
                    colorFilter: ColorFilter.mode(
                      context.colors.background.withValues(alpha: 0.4),
                      BlendMode.darken,
                    ),
                  ),
                ),
                padding: EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '#${guild.rank}',
                        style: TextStyle(
                          color: context.colors.background,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Spacer(),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: context.colors.background54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        guild.category,
                        style: TextStyle(
                          color: context.colors.textPrimary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            guild.name,
                            style: TextStyle(
                              color: context.colors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            '${guild.membersCount} Active Members',
                            style: TextStyle(
                              color: context.colors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${guild.weeklyXp} XP',
                          style: TextStyle(
                            color: context.colors.gold,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Weekly Score',
                          style: TextStyle(
                            color: context.colors.textMuted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
