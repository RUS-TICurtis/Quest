import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_message_metadata.dart';
import 'package:quest/features/interaction/messaging/data/models/room_participant.dart';
import 'package:quest/features/interaction/messaging/data/models/scheduled_message.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';
import 'package:quest/features/interaction/messaging/domain/chat_permissions.dart';
import 'package:quest/core/media/providers/cloudinary_service.dart';
import 'package:quest/core/network/network_info.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/features/intelligence/cortex/data/cortex_ai_service.dart';
import 'package:quest/features/intelligence/cortex/presentation/widgets/cortex_history_sheet.dart';
import 'chat_delta_handler.dart';
import 'chat_provider.dart';
import 'chat_repository_interface.dart';
export 'chat_repository_interface.dart';

part 'repository/chat_presence_part.dart';
part 'repository/chat_sync_part.dart';
part 'repository/chat_room_management_part.dart';
part 'repository/chat_thread_actions_part.dart';
part 'repository/chat_message_actions_part.dart';
part 'repository/chat_room_session_part.dart';
part 'repository/chat_scheduled_cortex_part.dart';
part 'repository/chat_send_part.dart';

abstract class _ChatRepoBase implements ChatRepository {
  final SupabaseClient _supabase;
  final NetworkInfo _networkInfo;
  final LocalDatabaseService _localDb;
  final LocalStorageService _localStorage;
  final CortexAiService _cortexService = CortexAiService();
  final List<String> _cortexSuggestions = [
    'How do I set goals?',
    'What is Quest?',
    'Help with daily habits',
  ];

  RealtimeChannel? _realtimeChannel;
  RealtimeChannel? _roomChannel;
  RealtimeChannel? _userPresenceChannel;
  AppLifecycleListener? _appLifecycleListener;
  Timer? _presenceIdleTimer;
  Timer? _presenceHeartbeatTimer;
  Timer? _presenceExpiryTimer;
  String? _presenceUserId;
  String? _localPresenceStatus;
  bool _presenceSubscribed = false;
  bool _globalPresenceSynced = false;
  final Map<String, String> _presenceStatusByUser = {};
  final Map<String, DateTime> _presenceUpdatedAtByUser = {};
  String? _activeRoomId;
  StreamController<List<ChatThread>>? _activeController;
  final StreamController<Map<String, bool>> _typingController =
      StreamController<Map<String, bool>>.broadcast();
  final Map<String, DateTime> _peerLastReadByRoom = {};
  final Map<String, bool> _peerPresentByRoom = {};
  final Map<String, Set<String>> _typingUsersByRoom = {};
  StreamSubscription<bool>? _connectivitySub;
  Timer? _syncDebounce;
  bool _isSyncingOutbox = false;
  late final ChatDeltaHandler _deltaHandler;
  final Future<void> Function(String roomId, String userId, bool isMuted)?
      _remoteMuteSyncOverride;
  final String? Function()? _currentUserIdOverride;

  _ChatRepoBase(
    this._supabase,
    this._networkInfo,
    this._localDb,
    this._localStorage, {
    @visibleForTesting Future<void> Function(String roomId, String userId, bool isMuted)?
        remoteMuteSyncOverride,
    @visibleForTesting String? Function()? currentUserIdOverride,
  })  : _remoteMuteSyncOverride = remoteMuteSyncOverride, // ignore: prefer_initializing_formals
        _currentUserIdOverride = currentUserIdOverride { // ignore: prefer_initializing_formals
    _deltaHandler = ChatDeltaHandler(
      localDb: _localDb,
      localStorage: _localStorage,
      notifyLocalChange: _notifyLocalChange,
      hydrateMissingRoom: _hydrateSingleRoom,
      onIncomingMessageNotification: _notifyIncomingChatIfNeeded,
      getActiveRoomId: () => _activeRoomId,
    );
  }


  final List<ScheduledMessage> _localScheduledFallback = [];
  String _resolveUserId() =>
      _currentUserIdOverride?.call() ?? _supabase.auth.currentUser?.id ?? 'me';

  Future<void> _hydrateSingleRoom(String roomId, String userId);
  void _notifyIncomingChatIfNeeded(
    Map<String, dynamic> row, {
    required String currentUserId,
  });
  Future<void> _ensureGlobalPresence(String userId);
  // ignore: unused_element_parameter
  Future<void> _syncThreads(String userId, {bool flushOutbox = true});
  Future<void> _syncOutbox(String userId);
  String _lastMessagePreview(MessageType type, String text, String? fileName);
  Future<void> _handleCortexInteraction(
    String roomId,
    String prompt, {
    String? audioFilePath,
  });
  Future<String?> _sendPayloadToRemote({
    required String roomId,
    required String senderId,
    required String text,
    required String typeStr,
    required String timeIso,
    String? mediaUrl,
    String? localMediaPath,
    String? fileName,
    int? fileSize,
    String? linkTitle,
    String? linkSubtitle,
    String? linkTargetRoute,
    String? clientId,
    Map<String, dynamic> metadata = const {},
  });

  void dispose() {
    _syncDebounce?.cancel();
    _connectivitySub?.cancel();
    _presenceIdleTimer?.cancel();
    _presenceHeartbeatTimer?.cancel();
    _presenceExpiryTimer?.cancel();
    _appLifecycleListener?.dispose();
    _realtimeChannel?.unsubscribe();
    _roomChannel?.unsubscribe();
    _userPresenceChannel?.unsubscribe();
    _typingController.close();
    _activeController?.close();
  }

  void _notifyLocalChange(String userId) {
    if (_activeController != null && !_activeController!.isClosed) {
      _activeController!.add(_buildThreadsFromLocal(userId));
    }
  }

  @override
  Stream<List<ChatThread>> getThreadsStream() async* {
    final userId = _supabase.auth.currentUser?.id ?? 'me';

    if (userId != 'me') {
      unawaited(_ensureGlobalPresence(userId));
      _syncThreads(userId);

      // Flush pending outbox messages automatically on network reconnection
      _connectivitySub?.cancel();
      _connectivitySub = _networkInfo.onConnectivityChanged.listen((connected) {
        if (connected) {
          _syncOutbox(userId);
        }
      });

      // TDLib-style incremental delta subscriptions (no N+1 full-inbox resync storm)
      _realtimeChannel?.unsubscribe();
      _realtimeChannel = _supabase
          .channel('chat_updates_for_$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'chat_messages',
            callback: (payload) {
              unawaited(
                _deltaHandler.applyMessageDelta(
                  payload,
                  currentUserId: userId,
                ),
              );
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'chat_rooms',
            callback: (payload) {
              unawaited(
                _deltaHandler.applyRoomDelta(
                  payload,
                  currentUserId: userId,
                ),
              );
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'chat_participants',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'userId',
              value: userId,
            ),
            callback: (payload) {
              unawaited(
                _deltaHandler.applyParticipantDelta(
                  payload,
                  currentUserId: userId,
                ),
              );
            },
          )
          .subscribe();
    }

    // Yield initial local snapshot
    yield _buildThreadsFromLocal(userId);

    // Watch BOTH chat rooms AND chat messages streams for instantaneous reactive updates
    final controller = StreamController<List<ChatThread>>.broadcast();
    _activeController = controller;

    final sub1 = _localDb.onChatRoomsChanged.listen((_) {
      if (!controller.isClosed) controller.add(_buildThreadsFromLocal(userId));
    });
    final sub2 = _localDb.onChatMessagesChanged.listen((_) {
      if (!controller.isClosed) controller.add(_buildThreadsFromLocal(userId));
    });

    try {
      await for (final threads in controller.stream) {
        yield threads;
      }
    } finally {
      await _connectivitySub?.cancel();
      _connectivitySub = null;
      await sub1.cancel();
      await sub2.cancel();
      await controller.close();
      if (_activeController == controller) {
        _activeController = null;
      }
    }
  }

  static String _formatMessageTime(String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw;
    final hour = dt.hour;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    return '$h12:$minute $period';
  }

  static String _formatThreadListTime(String raw) {
    if (raw.isEmpty) return '';
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw; // already formatted like "11:35 AM"
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;
    if (diff == 0) return _formatMessageTime(raw);
    if (diff == 1) return 'Yesterday';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}';
  }

  LocalChatRoom _copyRoomWith(
    LocalChatRoom room, {
    String? name,
    String? avatarUrl,
    String? userHandle,
    String? lastMessageText,
    String? lastMessageTime,
    int? unreadCount,
    int? memberCount,
    bool? isArchived,
    String? draftText,
    bool clearDraft = false,
    String? currentUserRole,
  }) {
    return LocalChatRoom(
      roomId: room.roomId,
      name: name ?? room.name,
      lastMessageText: lastMessageText ?? room.lastMessageText,
      lastMessageTime: lastMessageTime ?? room.lastMessageTime,
      unreadCount: unreadCount ?? room.unreadCount,
      isAiCoach: room.isAiCoach,
      roomType: room.roomType,
      avatarUrl: avatarUrl ?? room.avatarUrl,
      userHandle: userHandle ?? room.userHandle,
      otherUserId: room.otherUserId,
      memberCount: memberCount ?? room.memberCount,
      isArchived: isArchived ?? room.isArchived,
      draftText: clearDraft ? null : (draftText ?? room.draftText),
      currentUserRole: currentUserRole ?? room.currentUserRole,
    );
  }

  List<ChatThread> _buildThreadsFromLocal(String userId) {
    // Ensure AI Coach is seeded if missing
    if (!_localDb.containsChatRoom('ai_coach')) {
      final now = DateTime.now();
      final welcomeTime = _formatMessageTime(now.toIso8601String());
      _localDb.putChatRoom(LocalChatRoom(
          roomId: 'ai_coach',
          name: 'Cortex - AI Guide',
          lastMessageText: 'I am Cortex, your personal guide and coach.',
          lastMessageTime: welcomeTime,
          unreadCount: 0,
          isAiCoach: true,
        ),
      );
      _localDb.putChatMessage(LocalChatMessage(
          messageId: 'cortex_welcome',
          roomId: 'ai_coach',
          text: 'Greetings, Explorer. I am Cortex—your personal guide and high-performance coach within Quest. Whether you need strategy for conquering habits, designing your daily routine, analyzing challenges, or unlocking momentum, I am with you.',
          senderId: 'cortex',
          createdAt: now.toIso8601String(),
          type: 'text',
          isPending: false,
        ),
      );
    }

    if (!_localDb.containsChatRoom('saved_messages')) {
      final now = DateTime.now();
      final savedTime = _formatMessageTime(now.toIso8601String());
      _localDb.putChatRoom(
        LocalChatRoom(
          roomId: 'saved_messages',
          name: 'Saved Messages',
          lastMessageText: 'Save notes, links, voice memos & drafts here',
          lastMessageTime: savedTime,
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'saved',
        ),
      );
      _localDb.putChatMessage(
        LocalChatMessage(
          messageId: 'saved_messages_welcome',
          roomId: 'saved_messages',
          text:
              '📌 Welcome to Saved Messages! Text yourself notes, voice memos, links, or forward messages here anytime.',
          senderId: userId,
          createdAt: now.toIso8601String(),
          type: 'text',
          isPending: false,
        ),
      );
    }

    final threads = <ChatThread>[];
    final pinnedSet = _localStorage.getPinnedThreadIds();
    final mutedSet = _localStorage.getMutedThreadIds();
    final unreadSet = _localStorage.getMarkedUnreadThreadIds();
    final archivedSet = _localStorage.getArchivedThreadIds();

    for (var localRoom in _localDb.allChatRooms) {
      if (localRoom.roomId.startsWith('ai_coach_hist_')) continue;
      final localMessages =
          _localDb.allChatMessages
              .where((m) => m.roomId == localRoom.roomId)
              .toList()
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      final hiddenMessageIds = _localStorage.getHiddenMessageIds();
      // Deduplicate optimistic temp rows when a confirmed server row sharing
      // the same clientId is already present in memory.
      final confirmedClientIds = <String>{
        for (final m in localMessages)
          if (!m.isPending &&
              m.clientId != null &&
              m.clientId!.isNotEmpty &&
              m.messageId != m.clientId)
            m.clientId!,
      };
      final messages = localMessages
          .where((m) =>
              !hiddenMessageIds.contains(m.messageId) &&
              !(m.messageId == m.clientId &&
                  confirmedClientIds.contains(m.messageId)))
          .map<ChatMessage>((m) {
        Map<String, dynamic> meta = const {};
        if (m.metadataJson != null && m.metadataJson!.isNotEmpty) {
          try {
            meta = jsonDecode(m.metadataJson!) as Map<String, dynamic>;
          } catch (e) {
            debugPrint('[ChatRepository] _buildThreadsFromLocal metadataJson decode error: $e');
          }
        }

        ReplyData? replyTo;
        if (meta['replyTo'] is Map<String, dynamic>) {
          final r = meta['replyTo'] as Map<String, dynamic>;
          replyTo = ReplyData(
            originalMessageId: r['originalMessageId'] as String? ?? '',
            senderId: r['senderId'] as String? ?? '',
            senderName: r['senderName'] as String? ?? '',
            previewText: r['previewText'] as String? ?? '',
          );
        }

        PollData? pollData;
        if (meta['pollData'] is Map<String, dynamic>) {
          final p = meta['pollData'] as Map<String, dynamic>;
          final opts = (p['options'] as List<dynamic>? ?? [])
              .map(
                (o) => PollOption(
                  id: o['id'] as String? ?? '',
                  title: o['title'] as String? ?? '',
                  voterUserIds: (o['voterUserIds'] as List<dynamic>?)
                          ?.map((e) => e.toString())
                          .toList() ??
                      const [],
                ),
              )
              .toList();
          pollData = PollData(
            question: p['question'] as String? ?? m.text,
            options: opts,
            isMultipleAnswers: p['isMultipleAnswers'] as bool? ??
                p['isMultipleChoice'] as bool? ??
                false,
          );
        }

        final reactions = (meta['reactions'] as List<dynamic>? ?? [])
            .map(
              (r) => BubbleReaction(
                emoji: r['emoji'] as String? ?? '',
                userIds: (r['userIds'] as List<dynamic>?)
                        ?.map((e) => e.toString())
                        .toList() ??
                    const [],
                count: (r['count'] as num?)?.toInt() ?? 1,
              ),
            )
            .where((r) => r.emoji.isNotEmpty)
            .toList();

        final sentAt = DateTime.tryParse(m.createdAt);
        final peerLastRead = _peerLastReadByRoom[localRoom.roomId];
        final isPeerPresent = _peerPresentByRoom[localRoom.roomId] == true;
        final MessageStatus computedStatus;
        if (m.isFailed) {
          computedStatus = MessageStatus.error;
        } else if (m.isPending) {
          computedStatus = MessageStatus.pending;
        } else if ((meta['isRead'] == true) ||
            (peerLastRead != null &&
                sentAt != null &&
                !sentAt.toUtc().isAfter(peerLastRead.toUtc()))) {
          computedStatus = MessageStatus.read;
        } else if (isPeerPresent) {
          computedStatus = MessageStatus.delivered;
        } else {
          computedStatus = MessageStatus.sent;
        }

        final parsedMeta = ChatMessageMetadata.fromMap(meta);
        int parsedVoiceSec = (meta['voiceDurationSeconds'] as num?)?.toInt() ?? 0;
        if (parsedVoiceSec <= 0 && m.type == MessageType.voiceNote.name) {
          final match = RegExp(r'\((\d+):(\d{2})\)').firstMatch(m.text);
          if (match != null) {
            final mins = int.tryParse(match.group(1) ?? '0') ?? 0;
            final secs = int.tryParse(match.group(2) ?? '0') ?? 0;
            parsedVoiceSec = (mins * 60) + secs;
          }
        }
        final resolvedMediaUrl = (m.mediaUrl != null && m.mediaUrl!.isNotEmpty)
            ? m.mediaUrl
            : m.localMediaPath;

        return ChatMessage(
          id: m.messageId,
          clientId: m.clientId,
          text: m.text,
          isMe: m.senderId == userId || m.senderId == 'me',
          time: _formatMessageTime(m.createdAt),
          sentAt: sentAt,
          type: MessageType.values.firstWhere(
            (e) => e.toString().split('.').last == m.type,
            orElse: () => MessageType.text,
          ),
          status: computedStatus,
          voiceDurationSeconds: parsedVoiceSec,
          mediaUrl: resolvedMediaUrl,
          fileName: m.fileName,
          fileSize: m.fileSize,
          linkTitle: m.linkTitle,
          linkSubtitle: m.linkSubtitle,
          linkTargetRoute: m.linkTargetRoute,
          replyTo: replyTo,
          pollData: pollData,
          reactions: reactions,
          waveform: parsedMeta.waveform,
          isPinned: meta['isPinned'] as bool? ?? false,
          metadata: parsedMeta,
        );
      }).toList();

      final isPinned = pinnedSet.contains(localRoom.roomId) ||
          localRoom.roomId == 'saved_messages';
      final isMuted = mutedSet.contains(localRoom.roomId);
      final isMarkedUnread = unreadSet.contains(localRoom.roomId);

      String displayName = localRoom.name;
      String? avatarUrl = localRoom.avatarUrl;
      String? userHandle = localRoom.userHandle;
      final profileLookupKey = localRoom.otherUserId ?? localRoom.roomId;
      final cachedProfile = _localDb.getCachedProfile(profileLookupKey);
      if (cachedProfile != null) {
        if (cachedProfile.name.isNotEmpty) {
          displayName = cachedProfile.name;
        } else if (cachedProfile.username != null && cachedProfile.username!.isNotEmpty) {
          displayName = cachedProfile.username!;
        }
        avatarUrl ??= cachedProfile.avatarUrl;
        userHandle ??= cachedProfile.username;
      }

      final isGroup = localRoom.roomType == 'group' ||
          localRoom.roomType == 'community' ||
          localRoom.roomType == 'event' ||
          localRoom.roomId.startsWith('grp_') ||
          localRoom.roomId.startsWith('group_');
      final isChannel = localRoom.roomType == 'channel' ||
          localRoom.roomId.startsWith('chn_') ||
          localRoom.roomId.startsWith('channel_');
      final pinnedMsg = messages.where((m) => m.isPinned).lastOrNull;
      final latestMsg = messages.isNotEmpty ? messages.last : null;
      final effectiveSubtitle = (latestMsg != null && latestMsg.text.isNotEmpty)
          ? latestMsg.text
          : latestMsg != null
              ? switch (latestMsg.type) {
                  MessageType.image => '📷 Photo',
                  MessageType.video => '🎥 Video',
                  MessageType.gif => '🎬 GIF',
                  MessageType.sticker => '✨ Sticker',
                  MessageType.voiceNote => '🎤 Voice note',
                  MessageType.file => latestMsg.fileName ?? '📎 File',
                  MessageType.poll => '📊 Poll',
                  MessageType.location => '📍 Location',
                  MessageType.profileCard => '👤 Profile',
                  _ => localRoom.lastMessageText,
                }
              : localRoom.lastMessageText;
      final effectiveTime = (latestMsg != null && latestMsg.sentAt != null)
          ? _formatThreadListTime(latestMsg.sentAt!.toIso8601String())
          : (latestMsg != null && latestMsg.time.isNotEmpty)
              ? latestMsg.time
              : _formatThreadListTime(localRoom.lastMessageTime);

      final isArchived =
          localRoom.isArchived || archivedSet.contains(localRoom.roomId);
      final peerId = localRoom.otherUserId;
      final globalStatus =
          peerId == null ? null : _presenceStatusByUser[peerId];
      final hasPresence = _globalPresenceSynced &&
          !localRoom.isAiCoach &&
          !isGroup &&
          !isChannel;
      final isPeerOnline = hasPresence
          ? globalStatus == 'online'
          : _peerPresentByRoom[localRoom.roomId] == true;
      final isPeerAway = hasPresence && globalStatus == 'away';
      final peerAwayText = isPeerAway
          ? 'away'
          : (hasPresence && !isPeerOnline ? 'offline' : null);

      threads.add(
        ChatThread(
          id: localRoom.roomId,
          title: localRoom.isAiCoach ? 'Cortex - AI Guide' : displayName,
          subtitle: effectiveSubtitle,
          time: effectiveTime,
          unread: isMarkedUnread ? (localRoom.unreadCount > 0 ? localRoom.unreadCount : 1) : localRoom.unreadCount,
          isAiCoach: localRoom.isAiCoach,
          otherUserId: localRoom.otherUserId,
          aiSuggestions: localRoom.isAiCoach ? List.unmodifiable(_cortexSuggestions) : const [],
          isPinned: isPinned,
          isMuted: isMuted,
          isGroup: isGroup,
          isChannel: isChannel,
          isOnline: isPeerOnline,
          isAway: isPeerAway,
          lastSeenText: peerAwayText,
          memberCount: localRoom.memberCount,
          userHandle: userHandle,
          avatarUrl: avatarUrl,
          pinnedMessageText: pinnedMsg?.text,
          messages: messages,
          isArchived: isArchived,
          draftText: localRoom.draftText,
          currentUserRole: localRoom.currentUserRole,
        ),
      );
    }

    // Deterministic TDLib-style sorting: pinned first, latest activity descending, ID tie-breaker
    threads.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      final aTime = a.messages.isNotEmpty ? a.messages.last.sentAt : null;
      final bTime = b.messages.isNotEmpty ? b.messages.last.sentAt : null;
      if (aTime != null && bTime != null) {
        final cmp = bTime.compareTo(aTime);
        if (cmp != 0) return cmp;
      } else if (aTime != null) {
        return -1;
      } else if (bTime != null) {
        return 1;
      }
      return a.id.compareTo(b.id);
    });

    return threads;
  }

}

class SupabaseChatRepository extends _ChatRepoBase
    with
        _ChatPresencePart,
        _ChatSyncPart,
        _ChatRoomManagementPart,
        _ChatThreadActionsPart,
        _ChatMessageActionsPart,
        _ChatRoomSessionPart,
        _ChatScheduledCortexPart,
        _ChatSendPart {
  SupabaseChatRepository(
    super._supabase,
    super._networkInfo,
    super._localDb,
    super._localStorage, {
    @visibleForTesting super.remoteMuteSyncOverride,
    @visibleForTesting super.currentUserIdOverride,
  });
}
