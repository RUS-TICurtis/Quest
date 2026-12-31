import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/connect/data/connect_tab_provider.dart';

/// Text-only 4-pillar top navigation bar for Connect (`Chats`, `Guilds`,
/// `Events`, `Radar`) with a pinned contextual Search button on the far right.
class ConnectTopTabBar extends StatelessWidget {
  final int activeIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onSearchTap;
  final VoidCallback? onCallsTap;
  final int unreadMissedCalls;
  final bool isSearchActive;

  const ConnectTopTabBar({
    super.key,
    required this.activeIndex,
    required this.onSelect,
    required this.onSearchTap,
    this.onCallsTap,
    this.unreadMissedCalls = 0,
    this.isSearchActive = false,
  });

  static const IconData _phoneIcon = LucideIcons.phone;
  static const IconData _searchIcon = LucideIcons.search;
  static const IconData _closeIcon = LucideIcons.x;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final activePillar = ConnectPillar.fromIndex(activeIndex);

    return SizedBox(
      height: 54,
      child: Padding(
        padding: const EdgeInsets.only(left: 14, right: 6),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(ConnectPillar.values.length, (i) {
                    final pillar = ConnectPillar.values[i];
                    final isActive = i == activeIndex;

                    return Padding(
                      padding: EdgeInsets.only(
                        right: i == ConnectPillar.values.length - 1 ? 4 : 18,
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          if (!isActive) {
                            HapticFeedback.selectionClick();
                            onSelect(i);
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 6,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 160),
                                style: TextStyle(
                                  fontSize: 18,
                                  height: 1.15,
                                  fontWeight: isActive
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  letterSpacing: -0.3,
                                  color: isActive
                                      ? colors.textPrimary
                                      : colors.textMuted,
                                ),
                                child: Text(
                                  pillar.title,
                                  maxLines: 1,
                                  softWrap: false,
                                ),
                              ),
                              const SizedBox(height: 4),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeOutCubic,
                                height: 2.5,
                                width: isActive ? 20 : 0,
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? colors.questBlue
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(width: 4),
            if (onCallsTap != null)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: 'Calls',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    icon: Icon(
                      _phoneIcon,
                      color: colors.textPrimary,
                      size: 19,
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      onCallsTap!();
                    },
                  ),
                  if (unreadMissedCalls > 0)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          unreadMissedCalls > 9 ? '9+' : '$unreadMissedCalls',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            IconButton(
              tooltip: 'Search ${activePillar.title}',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: Icon(
                isSearchActive ? _closeIcon : _searchIcon,
                color: isSearchActive ? colors.questBlue : colors.textPrimary,
                size: 20,
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                onSearchTap();
              },
            ),
          ],
        ),
      ),
    );
  }
}
