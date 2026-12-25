import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_repository.dart';
import 'package:quest/features/interaction/messaging/data/models/room_participant.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/edit_room_details_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/pocket_telemetry_card.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/room_info_hero_header.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/room_info_link_modal.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/room_info_metadata_section.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/room_info_quick_actions.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/info/room_info_shared_tabs.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/media_visibility_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Telegram-style flat, edge-to-edge Group & Channel Info Screen.
class RoomInfoScreen extends ConsumerStatefulWidget {
  final String roomId;

  const RoomInfoScreen({super.key, required this.roomId});

  @override
  ConsumerState<RoomInfoScreen> createState() => _RoomInfoScreenState();
}

class _RoomInfoScreenState extends ConsumerState<RoomInfoScreen> {
  RoomSharedContent _shared = const RoomSharedContent();
  int _totalMessages = 0;
  int _totalLocalBytes = 0;
  String? _roomNameOverride;
  String? _roomDescription;
  String? _roomHandle;
  bool _isUpdatingPhoto = false;
  String? _overrideAvatarUrl;

  bool get _isPocket =>
      widget.roomId == 'pocket' || widget.roomId == 'saved_messages';

  @override
  void initState() {
    super.initState();
    _loadHybridSharedContent();
  }

  Future<void> _loadHybridSharedContent() async {
    final localDb = ref.read(localDatabaseProvider);
    // Immediate local cache render
    final cached = localDb.getMessagesForRoom(widget.roomId);
    int localBytes = 0;
    if (_isPocket && !kIsWeb) {
      for (final m in cached) {
        final p = m.localMediaPath;
        if (p != null && p.isNotEmpty) {
          try {
            final f = File(p);
            if (await f.exists()) localBytes += await f.length();
          } catch (_) {}
        }
      }
    }
    if (mounted) {
      setState(() {
        _shared = RoomSharedContent.categorize(cached);
        _totalMessages = cached.length;
        _totalLocalBytes = localBytes;
      });
    }
    if (_isPocket) return;
    // Fetch real room description & handle (never use thread.subtitle / last message)
    try {
      final roomRow = await Supabase.instance.client
          .from('chat_rooms')
          .select('description, handle')
          .eq('id', widget.roomId)
          .maybeSingle();
      if (mounted && roomRow != null) {
        setState(() {
          final desc = (roomRow['description'] as String?)?.trim();
          _roomDescription = (desc != null && desc.isNotEmpty) ? desc : null;
          final handle = (roomRow['handle'] as String?)?.trim();
          _roomHandle = (handle != null && handle.isNotEmpty) ? handle : null;
        });
      }
    } catch (e) {
      debugPrint('[RoomInfoScreen] metadata fetch notice: $e');
    }
    // Background Supabase merge
    final merged = await RoomSharedContent.loadHybrid(localDb, widget.roomId);
    if (mounted) {
      setState(() {
        _shared = RoomSharedContent.categorize(merged);
        _totalMessages = merged.length;
      });
    }
  }

  Future<void> _editDescriptionDialog() async {
    final controller = TextEditingController(text: _roomDescription ?? '');
    final colors = context.colors;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'Edit Description',
          style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: controller,
          maxLines: 4,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(color: colors.textPrimary, fontSize: 14.5),
          decoration: InputDecoration(
            hintText: 'Add a description…',
            hintStyle: TextStyle(color: colors.textMuted),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.questBlue,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final nextDesc = controller.text.trim();
    controller.dispose();
    if (saved != true) return;
    try {
      await Supabase.instance.client
          .from('chat_rooms')
          .update({'description': nextDesc.isNotEmpty ? nextDesc : null})
          .eq('id', widget.roomId);
      if (mounted) {
        setState(() => _roomDescription = nextDesc.isNotEmpty ? nextDesc : null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Description updated')),
        );
      }
    } catch (e) {
      debugPrint('[RoomInfoScreen] description save error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't update description.")),
        );
      }
    }
  }

  Future<void> _pickAndUploadPhoto() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1440,
        maxHeight: 1440,
        imageQuality: 90,
      );
      if (picked == null) return;

      String finalPath = picked.path;
      if (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) {
        if (!mounted) return;
        final colors = context.colors;
        try {
          final cropped = await ImageCropper().cropImage(
            sourcePath: picked.path,
            aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
            compressQuality: 88,
            uiSettings: [
              AndroidUiSettings(
                toolbarTitle: 'Crop Photo',
                toolbarColor: colors.surface,
                toolbarWidgetColor: colors.textPrimary,
                activeControlsWidgetColor: colors.questBlue,
                backgroundColor: colors.background,
                cropStyle: CropStyle.circle,
                lockAspectRatio: true,
              ),
              IOSUiSettings(
                title: 'Crop Photo',
                cropStyle: CropStyle.circle,
                aspectRatioLockEnabled: true,
              ),
              WebUiSettings(context: context),
            ],
          );
          if (cropped == null) return;
          finalPath = cropped.path;
        } catch (e) {
          debugPrint('[RoomInfoScreen] crop fallback: $e');
        }
      }

      if (!mounted) return;
      setState(() => _isUpdatingPhoto = true);
      final uploadedUrl =
          await ref.read(chatRepositoryProvider).uploadContainerAvatar(finalPath);
      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Couldn't upload photo. Try again.")),
          );
        }
        return;
      }

      await Supabase.instance.client
          .from('chat_rooms')
          .update({'avatarUrl': uploadedUrl}).eq('id', widget.roomId);

      // Update local Drift cache immediately so chat header & list reflect the new avatar
      final localDb = ref.read(localDatabaseProvider);
      final cachedRoom = localDb.getChatRoom(widget.roomId);
      if (cachedRoom != null) {
        cachedRoom.avatarUrl = uploadedUrl;
        await localDb.putChatRoom(cachedRoom);
      }
      ref.invalidate(chatProvider);

      if (mounted) {
        setState(() => _overrideAvatarUrl = uploadedUrl);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Photo updated')),
        );
      }
    } catch (e) {
      debugPrint('[RoomInfoScreen] avatar update failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't update photo. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdatingPhoto = false);
    }
  }

  Future<void> _confirmClearHistory() async {
    final colors = context.colors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text('Clear Chat History?',
            style: TextStyle(color: colors.textPrimary)),
        content: Text(
          'Removes messages from this device.',
          style: TextStyle(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colors.crimson),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref.read(chatProvider.notifier).clearHistory(widget.roomId);
      await _loadHybridSharedContent();
    }
  }

  Future<void> _confirmLeave(bool isChannel) async {
    final colors = context.colors;
    final label = isChannel ? 'Channel' : 'Group';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text('Leave $label?', style: TextStyle(color: colors.textPrimary)),
        content: Text(
          'You will be removed from this ${label.toLowerCase()}.',
          style: TextStyle(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colors.crimson),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Leave', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref.read(chatProvider.notifier).deleteThread(widget.roomId);
      if (mounted) context.go('/connect');
    }
  }

  String _mediaVisibilityLabel(String mode) {
    switch (mode) {
      case 'show':
        return 'Show in Gallery';
      case 'hide':
        return 'Hide from Gallery';
      default:
        return 'Default';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final threads = ref.watch(chatProvider).value?.threads ?? const <ChatThread>[];
    final thread = threads.where((t) => t.id == widget.roomId).firstOrNull;
    final participantsAsync = ref.watch(roomParticipantsProvider(widget.roomId));
    final participants = participantsAsync.value ?? const <RoomParticipant>[];
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;

    final isPocket = _isPocket;
    final currentUser = isPocket ? ref.watch(userProvider).value : null;
    final isChannel = thread?.isChannel ?? false;
    final roomName = isPocket
        ? 'My Pocket'
        : (_roomNameOverride ?? thread?.title ?? (isChannel ? 'Channel' : 'Group'));
    final avatarUrl = isPocket
        ? currentUser?.avatarUrl
        : (_overrideAvatarUrl ?? thread?.avatarUrl);
    final memberCount = thread?.memberCount ?? participants.length;
    final subtitle = isPocket
        ? '$_totalMessages ${_totalMessages == 1 ? 'item' : 'items'} saved'
        : (isChannel
            ? '$memberCount ${memberCount == 1 ? 'subscriber' : 'subscribers'}'
            : '$memberCount ${memberCount == 1 ? 'member' : 'members'}');

    final myRole = thread?.currentUserRole?.toLowerCase();
    final isAdmin = !isPocket && (myRole == 'creator' || myRole == 'admin');
    final showMembersTab = !isPocket && (!isChannel || isAdmin);
    final linkText = (thread?.userHandle?.isNotEmpty ?? false)
        ? ChatLinkConfig.containerLink(thread!.userHandle!)
        : '${ChatLinkConfig.containerDomainPrefix}${widget.roomId.length > 8 ? widget.roomId.substring(0, 8) : widget.roomId}';

    final tabLabels = [
      if (showMembersTab) 'Members',
      'Media',
      'Files',
      'Links',
      'Voice',
      'GIFs',
    ];

    void openLinkModal() => RoomInfoLinkModal.show(
          context,
          roomId: widget.roomId,
          title: roomName,
          avatarUrl: avatarUrl,
          linkText: linkText,
          isAdmin: isAdmin,
        );

    return DefaultTabController(
      length: tabLabels.length,
      child: Scaffold(
        backgroundColor: colors.background,
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            RoomInfoHeroHeader(
              title: roomName,
              subtitle: subtitle,
              avatarUrl: avatarUrl,
              isAdmin: isAdmin,
              isChannel: isChannel,
              isUpdatingPhoto: _isUpdatingPhoto,
              onBack: () => context.pop(),
              onShowLinkModal: openLinkModal,
              onSearch: () => context.pop('search'),
              onLeave: () => _confirmLeave(isChannel),
              onSetPhoto: isAdmin ? _pickAndUploadPhoto : null,
            ),
            if (isPocket)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: PocketTelemetryCard(
                    totalMessages: _totalMessages,
                    shared: _shared,
                    totalLocalBytes: _totalLocalBytes,
                  ),
                ),
              )
            else
              SliverToBoxAdapter(
                child: RoomInfoQuickActions(
                  isChannel: isChannel,
                  isMuted: thread?.isMuted ?? false,
                  isAdmin: isAdmin,
                  onToggleMute: () =>
                      ref.read(chatProvider.notifier).toggleMuteThread(widget.roomId),
                  onSearch: () => context.pop('search'),
                  onShare: openLinkModal,
                  onPrimaryAction: () {
                    if (isAdmin) {
                      context.push('/connect/room/${widget.roomId}/permissions');
                    } else if (isChannel) {
                      _confirmLeave(true);
                    } else {
                      openLinkModal();
                    }
                  },
                ),
              ),
            const SliverToBoxAdapter(child: FlatSectionBand(height: 12)),
            SliverToBoxAdapter(
              child: RoomInfoMetadataSection(
                roomId: widget.roomId,
                description: isPocket
                    ? (currentUser?.bio?.trim().isNotEmpty == true
                        ? currentUser!.bio!.trim()
                        : 'Your private space for notes, links, and saved media.')
                    : _roomDescription,
                handle: isPocket
                    ? (currentUser?.username?.trim().isNotEmpty == true
                        ? '@${currentUser!.username!.trim().replaceFirst('@', '')}'
                        : null)
                    : (_roomHandle ?? thread?.userHandle),
                isMuted: thread?.isMuted ?? false,
                isAdmin: isAdmin,
                isChannel: isChannel,
                onEditDescription: isAdmin ? _editDescriptionDialog : null,
                onEditDetails: isAdmin
                    ? () => EditRoomDetailsSheet.show(
                          context,
                          initialName: roomName,
                          initialDescription: _roomDescription,
                          initialHandle: _roomHandle ?? thread?.userHandle,
                          avatarUrl: avatarUrl,
                          isChannel: isChannel,
                          onChangePhoto: _pickAndUploadPhoto,
                          onSave: ({
                            required String name,
                            required String description,
                            String? handle,
                          }) async {
                            final messenger = ScaffoldMessenger.of(this.context);
                            try {
                              await Supabase.instance.client
                                  .from('chat_rooms')
                                  .update({
                                'name': name,
                                'description': description.isNotEmpty
                                    ? description
                                    : null,
                                'handle': handle,
                              }).eq('id', widget.roomId);

                              final localDb = ref.read(localDatabaseProvider);
                              final cachedRoom =
                                  localDb.getChatRoom(widget.roomId);
                              if (cachedRoom != null) {
                                cachedRoom.name = name;
                                await localDb.putChatRoom(cachedRoom);
                              }
                              ref.invalidate(chatProvider);

                              if (mounted) {
                                setState(() {
                                  _roomNameOverride = name;
                                  _roomDescription = description.isNotEmpty
                                      ? description
                                      : null;
                                  _roomHandle = handle;
                                });
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text('Details updated'),
                                  ),
                                );
                              }
                              return true;
                            } catch (e) {
                              debugPrint(
                                '[RoomInfoScreen] details save error: $e',
                              );
                              if (mounted) {
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text("Couldn't update details."),
                                  ),
                                );
                              }
                              return false;
                            }
                          },
                        )
                    : null,
                mediaVisibilityLabel: _mediaVisibilityLabel(
                  ref
                      .read(localStorageServiceProvider)
                      .getRoomMediaVisibility(widget.roomId),
                ),
                onToggleMute: () => ref
                    .read(chatProvider.notifier)
                    .toggleMuteThread(widget.roomId),
                onOpenLinkModal: openLinkModal,
                onOpenMediaVisibility: () async {
                  HapticFeedback.lightImpact();
                  await MediaVisibilitySheet.show(
                    context,
                    roomId: widget.roomId,
                  );
                },
                onClearHistory: _confirmClearHistory,
                onLeave: () => _confirmLeave(isChannel),
              ),
            ),
            const SliverToBoxAdapter(child: FlatSectionBand(height: 12)),
            SliverPersistentHeader(
              pinned: true,
              delegate: StickyTabBarDelegate(
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorColor: colors.questBlue,
                  indicatorWeight: 3,
                  labelColor: colors.questBlue,
                  unselectedLabelColor: colors.textMuted,
                  labelStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                  tabs: [for (final label in tabLabels) Tab(text: label)],
                ),
              ),
            ),
          ],
          body: Container(
            color: colors.surface,
            child: TabBarView(
              children: [
                if (showMembersTab)
                  RoomMembersTab(
                    roomId: widget.roomId,
                    participants: participants,
                    isLoading: participantsAsync.isLoading,
                    isAdmin: isAdmin,
                    currentUserId: currentUserId,
                    onRolesChanged: () =>
                        ref.invalidate(roomParticipantsProvider(widget.roomId)),
                  ),
                RoomMediaGridTab(
                  items: _shared.media,
                  emptyIcon: LucideIcons.image,
                  emptyLabel: 'No shared media yet',
                ),
                RoomMessageListTab(
                  items: _shared.files,
                  icon: LucideIcons.fileText,
                  emptyLabel: 'No shared files yet',
                  titleBuilder: (m) => m.fileName ?? 'Document',
                  subtitleBuilder: (m) => m.fileSize != null
                      ? '${(m.fileSize! / 1024).toStringAsFixed(1)} KB'
                      : m.createdAt,
                ),
                RoomMessageListTab(
                  items: _shared.links,
                  icon: LucideIcons.link2,
                  emptyLabel: 'No shared links yet',
                  titleBuilder: (m) => m.text,
                  subtitleBuilder: (m) => m.createdAt,
                ),
                RoomMessageListTab(
                  items: _shared.voice,
                  icon: LucideIcons.mic,
                  emptyLabel: 'No voice notes yet',
                  titleBuilder: (m) => m.text.isNotEmpty ? m.text : 'Voice Note',
                  subtitleBuilder: (m) => m.createdAt,
                ),
                RoomMediaGridTab(
                  items: _shared.gifs,
                  emptyIcon: LucideIcons.sparkles,
                  emptyLabel: 'No GIFs or stickers yet',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
