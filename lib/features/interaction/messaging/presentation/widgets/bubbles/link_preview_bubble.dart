import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/ngl_link_parser.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/tod_link_parser.dart';

class LinkPreviewBubble extends StatelessWidget {
  final String title;
  final String? url;
  final String? description;
  final bool isMe;

  const LinkPreviewBubble({
    super.key,
    required this.title,
    this.url,
    this.description,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final rawUrl = url ?? '';
    final isEventLink = rawUrl.startsWith('quest://events/');
    final nglHandle = parseQuestNglHandle(rawUrl);
    final todLink = parseTruthOrDareLink(rawUrl);
    final normalizedRaw = rawUrl.trim().toLowerCase();
    final isTodRoot = normalizedRaw == 'https://qwst.run/tod' ||
        normalizedRaw == 'qwst.run/tod';
    final expMatch = RegExp(
      r'(?:qwst\.run|questrun-one\.vercel\.app)/experience/([a-zA-Z0-9_-]+)',
    ).firstMatch(rawUrl);
    final isQuestHqLink = rawUrl.startsWith('quest://quests-hq') ||
        rawUrl.startsWith('/explore/quests-hq');
    final canOpen = isEventLink ||
        nglHandle != null ||
        todLink != null ||
        isTodRoot ||
        expMatch != null ||
        isQuestHqLink ||
        rawUrl.startsWith('/');
    final eventId =
        isEventLink ? rawUrl.replaceFirst('quest://events/', '') : null;

    return GestureDetector(
      onTap: !canOpen
          ? null
          : () {
              if (isEventLink && eventId != null && eventId.isNotEmpty) {
                context.push('/events/$eventId');
              } else if (nglHandle != null) {
                context.push('/ngl/$nglHandle');
              } else if (todLink != null && todLink.hasSession) {
                final params = <String, String>{};
                if (todLink.inviteId != null && todLink.inviteId!.isNotEmpty) {
                  params['inviteId'] = todLink.inviteId!;
                }
                if (todLink.peerUid != null && todLink.peerUid!.isNotEmpty) {
                  params['peerUid'] = todLink.peerUid!;
                }
                if (todLink.peerName != null && todLink.peerName!.isNotEmpty) {
                  params['peer'] = todLink.peerName!;
                }
                final uri = Uri(
                  path: '/tod/${todLink.sessionId}',
                  queryParameters: params.isEmpty ? null : params,
                );
                context.push(uri.toString());
              } else if (isTodRoot) {
                context.push('/tod');
              } else if (expMatch != null) {
                final router = GoRouter.of(context);
                final id = expMatch.group(1);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  router.push('/feed?experience=$id');
                });
              } else if (isQuestHqLink) {
                context.push('/explore/quests-hq');
              } else if (rawUrl.startsWith('/')) {
                context.push(rawUrl);
              }
            },
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isMe
              ? Colors.black.withValues(alpha: 0.2)
              : context.colors.background.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isMe ? Colors.white24 : context.colors.border,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: context.colors.questBlue.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                nglHandle != null
                    ? LucideIcons.venetianMask
                    : (todLink != null || isTodRoot)
                        ? LucideIcons.flame
                        : isQuestHqLink
                            ? LucideIcons.target
                            : isEventLink
                                ? LucideIcons.calendar
                                : LucideIcons.link,
                color: context.colors.questBlue,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  if (description != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ],
                  if (canOpen) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isEventLink
                              ? 'View event'
                              : nglHandle != null
                                  ? 'Send note'
                                  : (todLink != null || isTodRoot)
                                      ? 'Play Truth or Dare'
                                      : isQuestHqLink
                                          ? 'Open Quest HQ'
                                          : 'Open',
                          style: TextStyle(
                            color: context.colors.questBlue,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          LucideIcons.arrowRight,
                          color: context.colors.questBlue,
                          size: 12,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
