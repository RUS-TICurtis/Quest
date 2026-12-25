import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';

/// Snap Map-style "Friend Huddle" cluster pin: shows up to 3 overlapping
/// circular avatars with a crisp `+N` counter pill underneath.
class RadarFriendHuddleCluster extends StatelessWidget {
  final int totalCount;
  final List<RadarMapUser> previewUsers;

  const RadarFriendHuddleCluster({
    super.key,
    required this.totalCount,
    required this.previewUsers,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final visible = previewUsers.take(3).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (visible.isNotEmpty)
          SizedBox(
            height: 32,
            width: 32 + (visible.length - 1) * 14.0,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < visible.length; i++)
                  Positioned(
                    left: i * 14.0,
                    child: Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.background,
                        border: Border.all(color: Colors.white, width: 1.5),
                        boxShadow: const [
                          BoxShadow(blurRadius: 6, color: Colors.black45),
                        ],
                      ),
                      child: AppAvatar(
                        name: visible[i].name,
                        avatarUrl: visible[i].avatarUrl,
                        radius: 13,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Container(
          margin: const EdgeInsets.only(top: 2),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: colors.questBlue,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white, width: 1.5),
            boxShadow: const [
              BoxShadow(blurRadius: 6, color: Colors.black54),
            ],
          ),
          child: Text(
            '+$totalCount',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 10.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
