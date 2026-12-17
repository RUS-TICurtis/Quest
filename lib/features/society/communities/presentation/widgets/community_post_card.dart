import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:quest/features/society/communities/data/community_post.dart';
import 'package:quest/features/society/communities/data/communities_provider.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/core/utils/time_ago_formatter.dart';

class CommunityPostCard extends StatelessWidget {
  final CommunityPost post;
  final Community community;

  const CommunityPostCard({
    super.key,
    required this.post,
    required this.community,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Author Header
          Row(
            children: [
              AppAvatar(
                name: post.authorName,
                avatarUrl: post.authorAvatar,
                radius: 14,
              ),
              SizedBox(width: 8),
              Text(
                post.authorName,
                style: TextStyle(
                  color: context.colors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Spacer(),
              if (post.createdAt != null)
                Text(
                  TimeAgoFormatter.format(post.createdAt!),
                  style: TextStyle(
                    color: context.colors.textMuted,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
          SizedBox(height: 8),

          // Content
          Text(
            post.content,
            style: TextStyle(
              color: context.colors.textSecondary,
              fontSize: 14,
              height: 1.4,
            ),
          ),

          SizedBox(height: 12),

          // Actions
          Row(
            children: [
              _buildAction(
                icon: LucideIcons.arrowUp,
                label: post.upvotes.toString(),
                color: community.accentColor,
              ),
              SizedBox(width: 16),
              _buildAction(
                icon: LucideIcons.messageCircle,
                label: post.commentCount.toString(),
                color: context.colors.textMuted,
              ),
              Spacer(),
              Icon(
                LucideIcons.share2,
                size: 16,
                color: context.colors.textMuted,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAction({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
