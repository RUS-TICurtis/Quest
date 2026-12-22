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

class SupabaseChatRepository implements ChatRepository {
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

  SupabaseChatRepository(
    this._supabase,
    this._networkInfo,
    this._localDb,
    this._localStorage, {
    @visibleForTesting this._remoteMuteSyncOverride,
    @visibleForTesting this._currentUserIdOverride,
  }) {
    _deltaHandler = ChatDeltaHandler(
      localDb: _localDb,
      localStorage: _localStorage,
      notifyLocalChange: _notifyLocalChange,
      hydrateMissingRoom: _hydrateSingleRoom,
      onIncomingMessageNotification: _notifyIncomingChatIfNeeded,
      getActiveRoomId: () => _activeRoomId,
    );
  }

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

  @override
  void recordPresenceActivity() {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || userId != _presenceUserId) return;
    _presenceIdleTimer?.cancel();
    unawaited(_setPresenceStatus('online'));
    _presenceIdleTimer = Timer(
      const Duration(minutes: 5),
      () => unawaited(_setPresenceStatus('away')),
    );
  }

  Future<void> _ensureGlobalPresence(String userId) async {
    if (_presenceUserId == userId && _userPresenceChannel != null) return;
    _presenceIdleTimer?.cancel();
    _presenceUserId = userId;
    _localPresenceStatus = null;
    _presenceSubscribed = false;
    _globalPresenceSynced = false;
    _presenceStatusByUser.clear();
    _presenceUpdatedAtByUser.clear();
    _appLifecycleListener ??= AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          recordPresenceActivity();
        } else {
          _presenceIdleTimer?.cancel();
          unawaited(_setPresenceStatus('away'));
        }
      },
    );
    final previous = _userPresenceChannel;
    if (previous != null) {
      unawaited(_supabase.removeChannel(previous));
    }

    final channel = _supabase.channel('user_presence_for_$userId');
    _userPresenceChannel = channel;
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'user_presence',
          callback: (payload) {
            if (payload.eventType == PostgresChangeEvent.delete) {
              final id = payload.oldRecord['user_id']?.toString();
              if (id != null) {
                _presenceStatusByUser.remove(id);
                _presenceUpdatedAtByUser.remove(id);
              }
            } else {
              _applyPresenceRecord(payload.newRecord);
            }
            _notifyLocalChange(userId);
        })
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            _presenceSubscribed = true;
            recordPresenceActivity();
            unawaited(_loadFriendPresence(userId));
            _presenceHeartbeatTimer?.cancel();
            _presenceHeartbeatTimer = Timer.periodic(
              const Duration(seconds: 30),
              (_) {
                if (_localPresenceStatus == 'online') {
                  unawaited(_setPresenceStatus('online', force: true));
                }
              },
            );
            _presenceExpiryTimer?.cancel();
            _presenceExpiryTimer = Timer.periodic(
              const Duration(seconds: 30),
              (_) => _expireStalePresence(userId),
            );
          }
        });
  }

  Future<void> _loadFriendPresence(String userId) async {
    try {
      final rows = await _supabase
          .from('user_presence')
          .select('user_id, status, updated_at');
      _presenceStatusByUser.clear();
      _presenceUpdatedAtByUser.clear();
      for (final row in rows) {
        _applyPresenceRecord(row);
      }
      _globalPresenceSynced = true;
      _notifyLocalChange(userId);
    } catch (error) {
      debugPrint('[ChatRepository] Presence load failed: $error');
    }
  }

  void _applyPresenceRecord(Map<String, dynamic> row) {
    final id = row['user_id']?.toString();
    final status = row['status']?.toString();
    final updatedAt = DateTime.tryParse(row['updated_at']?.toString() ?? '');
    if (id == null ||
        id.isEmpty ||
        status == null ||
        (status != 'online' && status != 'away') ||
        updatedAt == null) {
      return;
    }
    final age = DateTime.now().toUtc().difference(updatedAt.toUtc());
    final maxAge = status == 'online'
        ? const Duration(seconds: 90)
        : const Duration(minutes: 30);
    if (age > maxAge) {
      _presenceStatusByUser.remove(id);
      _presenceUpdatedAtByUser.remove(id);
      return;
    }
    _presenceStatusByUser[id] = status;
    _presenceUpdatedAtByUser[id] = updatedAt;
  }

  void _expireStalePresence(String userId) {
    final now = DateTime.now().toUtc();
    final expiredIds = <String>[];
    for (final entry in _presenceStatusByUser.entries) {
      final updatedAt = _presenceUpdatedAtByUser[entry.key];
      if (updatedAt == null) continue;
      final maxAge = entry.value == 'online'
          ? const Duration(seconds: 90)
          : const Duration(minutes: 30);
      if (now.difference(updatedAt.toUtc()) > maxAge) expiredIds.add(entry.key);
    }
    if (expiredIds.isEmpty) return;
    for (final id in expiredIds) {
      _presenceStatusByUser.remove(id);
      _presenceUpdatedAtByUser.remove(id);
    }
    _notifyLocalChange(userId);
  }

  Future<void> _setPresenceStatus(String status, {bool force = false}) async {
    final channel = _userPresenceChannel;
    if (!_presenceSubscribed || channel == null) return;
    if (!force && _localPresenceStatus == status) return;
    try {
      await _supabase.rpc(
        'set_user_presence',
        params: {'p_status': status},
      );
      _localPresenceStatus = status;
    } catch (error) {
      debugPrint('[ChatRepository] Presence update failed: $error');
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

  Future<void> _hydrateSingleRoom(String roomId, String userId) async {
    try {
      final pData = await _supabase
          .from('chat_participants')
          .select()
          .eq('roomId', roomId)
          .eq('userId', userId)
          .maybeSingle();
      if (pData == null) return;
      final roomData = await _supabase
          .from('chat_rooms')
          .select()
          .eq('id', roomId)
          .maybeSingle();
      if (roomData == null) return;
      await _upsertRoomAndMessages(roomData, pData, userId);
    } catch (e) {
      debugPrint('[ChatRepository] _hydrateSingleRoom notice: $e');
    }
  }

  Future<void> _upsertRoomAndMessages(
    Map<String, dynamic> roomData,
    Map<String, dynamic> pData,
    String userId,
  ) async {
    final roomId = roomData['id'] as String;
    final existing = _localDb.getChatRoom(roomId);

    String resolvedRoomName = roomData['name'] ?? 'Chat';
    String? resolvedAvatarUrl =
        (roomData['avatarUrl'] ?? roomData['avatar_url']) as String?;
    String? resolvedUserHandle = roomData['handle'] as String?;
    String? otherUserId;
    int? memberCount;
    final isGroup = roomData['isGroup'] == true;
    final String resolvedRoomType = (roomData['room_type'] as String?) ??
        (isGroup ? 'group' : 'dm');
    final isDm = resolvedRoomType == 'dm' && !isGroup;

    if (isDm) {
      try {
        final otherPart = await _supabase
            .from('chat_participants')
            .select('userId, lastReadAt')
            .eq('roomId', roomId)
            .neq('userId', userId)
            .maybeSingle();

        if (otherPart != null && otherPart['userId'] != null) {
          otherUserId = otherPart['userId'] as String;
          final rawLastRead = otherPart['lastReadAt'] as String?;
          if (rawLastRead != null) {
            final parsed = DateTime.tryParse(rawLastRead);
            if (parsed != null) _peerLastReadByRoom[roomId] = parsed;
          }
          final otherProfile = await _supabase
              .from('profiles')
              .select('name, username, avatar_url')
              .eq('id', otherUserId)
              .maybeSingle();

          if (otherProfile != null) {
            final String? pName = otherProfile['name'] as String?;
            final String? pUsername = otherProfile['username'] as String?;
            final String? pAvatar = otherProfile['avatar_url'] as String?;
            if (pName != null && pName.trim().isNotEmpty) {
              resolvedRoomName = pName.trim();
            } else if (pUsername != null && pUsername.trim().isNotEmpty) {
              resolvedRoomName = pUsername.trim();
            }
            if (pUsername != null && pUsername.trim().isNotEmpty) {
              resolvedUserHandle = pUsername.trim();
            }
            if (pAvatar != null && pAvatar.trim().isNotEmpty) {
              resolvedAvatarUrl = pAvatar.trim();
            }
          }
        }
      } catch (e) {
        debugPrint('[ChatRepository] _syncThreads DM profile lookup error: $e');
      }
    } else {
      try {
        final roomParts = await _supabase
            .from('chat_participants')
            .select('userId')
            .eq('roomId', roomId);
        memberCount = (roomParts as List).length;
      } catch (e) {
        debugPrint('[ChatRepository] _syncThreads participant count error: $e');
      }
    }

    final isArchived = pData.containsKey('is_archived')
        ? (pData['is_archived'] == true)
        : (existing?.isArchived ??
            _localStorage.getArchivedThreadIds().contains(roomId));
    if (pData.containsKey('is_archived')) {
      await _localStorage.setThreadArchived(roomId, isArchived);
    }
    if (pData.containsKey('is_muted')) {
      await _localStorage.setThreadMuted(roomId, pData['is_muted'] == true);
    }

    final rawUnread = (pData['unread_count'] as num?)?.toInt() ?? 0;
    final effectiveUnread = roomId == _activeRoomId ? 0 : rawUnread;
    final localRoom = LocalChatRoom(
      roomId: roomId,
      name: resolvedRoomName,
      lastMessageText: roomData['lastMessageText'] ?? '',
      lastMessageTime: roomData['lastMessageTime'] ?? '',
      unreadCount: effectiveUnread,
      isAiCoach: false,
      roomType: resolvedRoomType,
      avatarUrl: resolvedAvatarUrl,
      userHandle: resolvedUserHandle,
      otherUserId: otherUserId,
      memberCount: memberCount,
      isArchived: isArchived,
      draftText: existing?.draftText,
      currentUserRole:
          (pData['role'] as String?) ?? existing?.currentUserRole,
    );
    await _localDb.putChatRoom(localRoom);
    await _syncRecentMessagesForRoom(roomId);
  }

  Future<void> _syncRecentMessagesForRoom(String roomId) async {
    final messagesData = await _supabase
        .from('chat_messages')
        .select()
        .eq('roomId', roomId)
        .order('createdAt', ascending: false)
        .limit(50);

    for (var m in messagesData) {
      final meta = m['metadata'];
      final serverId = m['id'] as String;
      final clientId = m['client_id'] as String?;
      final senderId = (m['senderId'] ?? '') as String;
      final msgText = (m['text'] ?? '') as String;
      final msgTime = (m['createdAt'] ?? m['time'] ?? '') as String;

      if (clientId != null && clientId.isNotEmpty) {
        await _localDb.deleteChatMessage(clientId);
      }

      final staleTempIds = _localDb.allChatMessages
          .where((local) =>
              local.messageId.startsWith('msg_') &&
              local.roomId == roomId &&
              local.senderId == senderId &&
              local.text == msgText &&
              local.createdAt == msgTime)
          .map((local) => local.messageId)
          .toList();
      for (final staleId in staleTempIds) {
        await _localDb.deleteChatMessage(staleId);
      }

      final localMsg = LocalChatMessage(
        messageId: serverId,
        roomId: roomId,
        text: msgText,
        senderId: senderId,
        createdAt: msgTime,
        type: m['type'] ?? 'text',
        isPending: false,
        isFailed: false,
        mediaUrl: m['media_url'] as String?,
        fileName: m['file_name'] as String?,
        fileSize: (m['file_size'] as num?)?.toInt(),
        linkTitle: m['linkTitle'] as String?,
        linkSubtitle: m['linkSubtitle'] as String?,
        linkTargetRoute: m['linkTargetRoute'] as String?,
        metadataJson:
            meta is Map ? jsonEncode(meta) : (meta is String ? meta : null),
      );
      await _localDb.putChatMessage(localMsg);
    }
  }

  Future<void> _syncThreads(String userId, {bool flushOutbox = true}) async {
    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) {
      return;
    }

    try {
      // Fast path: single-query RPC (eliminates cold-boot N+1 storm)
      try {
        final rpcRows = await _supabase.rpc('get_user_chat_threads');
        if (rpcRows is List) {
          for (final raw in rpcRows.cast<Map<String, dynamic>>()) {
            final roomId = raw['room_id']?.toString();
            if (roomId == null || roomId.isEmpty) continue;
            final existing = _localDb.getChatRoom(roomId);
            final isGroup = raw['is_group'] == true;
            final roomType =
                (raw['room_type'] as String?) ?? (isGroup ? 'group' : 'dm');
            final isDm = roomType == 'dm' && !isGroup;

            String resolvedName = (raw['room_name'] as String?) ?? 'Chat';
            String? resolvedHandle = raw['handle'] as String?;
            String? resolvedAvatar = raw['avatar_url'] as String?;
            final otherUserId = raw['other_user_id']?.toString();

            if (isDm) {
              final pName = raw['other_user_name'] as String?;
              final pUser = raw['other_user_username'] as String?;
              final pAvatar = raw['other_user_avatar_url'] as String?;
              if (pName != null && pName.trim().isNotEmpty) {
                resolvedName = pName.trim();
              } else if (pUser != null && pUser.trim().isNotEmpty) {
                resolvedName = pUser.trim();
              }
              if (pUser != null && pUser.trim().isNotEmpty) {
                resolvedHandle = pUser.trim();
              }
              if (pAvatar != null && pAvatar.trim().isNotEmpty) {
                resolvedAvatar = pAvatar.trim();
              }
              final peerReadRaw = raw['peer_last_read_at'] as String?;
              if (peerReadRaw != null) {
                final parsed = DateTime.tryParse(peerReadRaw);
                if (parsed != null) _peerLastReadByRoom[roomId] = parsed;
              }
            }

            final isArchived = raw['is_archived'] == true;
            await _localStorage.setThreadArchived(roomId, isArchived);
            if (raw.containsKey('is_muted')) {
              await _localStorage.setThreadMuted(
                roomId,
                raw['is_muted'] == true,
              );
            }
            final rawUnread = (raw['unread_count'] as num?)?.toInt() ?? 0;

            await _localDb.putChatRoom(LocalChatRoom(
                roomId: roomId,
                name: resolvedName,
                lastMessageText: (raw['last_message_text'] as String?) ?? '',
                lastMessageTime: (raw['last_message_time'] as String?) ?? '',
                unreadCount: roomId == _activeRoomId ? 0 : rawUnread,
                isAiCoach: false,
                roomType: roomType,
                avatarUrl: resolvedAvatar,
                userHandle: resolvedHandle,
                otherUserId: otherUserId,
                memberCount: (raw['member_count'] as num?)?.toInt(),
                isArchived: isArchived,
                draftText: existing?.draftText,
                currentUserRole:
                    (raw['current_user_role'] as String?) ?? existing?.currentUserRole,
              ),
            );
            await _syncRecentMessagesForRoom(roomId);
          }
          if (flushOutbox) {
            await _syncOutbox(userId);
          }
          return;
        }
      } catch (e) {
        debugPrint('[ChatRepository] get_user_chat_threads fallback: $e');
      }

      // Fallback path when RPC is not yet deployed
      final participantsData = await _supabase
          .from('chat_participants')
          .select()
          .eq('userId', userId);

      for (var pData in participantsData) {
        final roomId = pData['roomId'];
        final roomData = await _supabase
            .from('chat_rooms')
            .select()
            .eq('id', roomId)
            .single();
        await _upsertRoomAndMessages(roomData, pData, userId);
      }

      if (flushOutbox) {
        await _syncOutbox(userId);
      }
    } catch (_) {
      // Silent sync fallback
    }
  }

  Future<String?> _sendPayloadToRemote({
    required String roomId,
    required String senderId,
    required String text,
    required String timeIso,
    required String typeStr,
    String? clientId,
    String? mediaUrl,
    String? localMediaPath,
    String? fileName,
    int? fileSize,
    String? linkTitle,
    String? linkSubtitle,
    String? linkTargetRoute,
    Map<String, dynamic> metadata = const {},
  }) async {
    String targetRoomId = roomId;
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(roomId);
    if (!isUuid) {
      if (_localDb.getChatRoom(roomId) != null) {
        throw StateError('This conversation has not been created online');
      }
      targetRoomId = await getOrCreateRoomForUser(roomId);
    }

    try {
      final res = await _supabase.functions.invoke(
        'send-message',
        body: {
          'roomId': targetRoomId,
          'text': text,
          'time': timeIso,
          'type': typeStr,
          'client_id': ?clientId,
          'media_url': ?mediaUrl,
          'file_name': ?fileName,
          'file_size': ?fileSize,
          'linkTitle': ?linkTitle,
          'linkSubtitle': ?linkSubtitle,
          'linkTargetRoute': ?linkTargetRoute,
          if (metadata.isNotEmpty) 'metadata': metadata,
        },
      );
      final data = res.data;
      if (data is Map && data['id'] is String) {
        return data['id'] as String;
      }
      if (data is Map && data['message'] is Map && data['message']['id'] is String) {
        return data['message']['id'] as String;
      }
      return null;
    } catch (e) {
      debugPrint('[ChatRepository] send-message edge function failed, falling back to direct insert: $e');
      final inserted = await _supabase
          .from('chat_messages')
          .insert({
            'roomId': targetRoomId,
            'senderId': senderId,
            'text': text,
            'time': timeIso,
            'type': typeStr,
            'client_id': ?clientId,
            'media_url': ?mediaUrl,
            'file_name': ?fileName,
            'file_size': ?fileSize,
            'linkTitle': ?linkTitle,
            'linkSubtitle': ?linkSubtitle,
            'linkTargetRoute': ?linkTargetRoute,
            if (metadata.isNotEmpty) 'metadata': metadata,
          })
          .select('id')
          .maybeSingle();
      return inserted?['id'] as String?;
    }
  }

  Future<void> _syncOutbox(String userId) async {
    if (_isSyncingOutbox) return;
    // Clear any legacy local-only ai_coach messages mistakenly marked pending
    final staleAiCoach = _localDb.allChatMessages
        .where((m) => m.isPending && m.roomId == 'ai_coach')
        .toList();
    for (final m in staleAiCoach) {
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: m.messageId,
          roomId: m.roomId,
          text: m.text,
          senderId: m.senderId,
          createdAt: m.createdAt,
          type: m.type,
          isPending: false,
          mediaUrl: m.mediaUrl,
          fileName: m.fileName,
          fileSize: m.fileSize,
          linkTitle: m.linkTitle,
          linkSubtitle: m.linkSubtitle,
          linkTargetRoute: m.linkTargetRoute,
          metadataJson: m.metadataJson,
        ),
      );
    }

    final pendingMessages = _localDb.allChatMessages
        .where(
          (m) =>
              m.isPending &&
              m.senderId == userId &&
              m.roomId != 'ai_coach' &&
              m.roomId != 'saved_messages',
        )
        .toList();
    if (pendingMessages.isEmpty) return;

    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) return;

    _isSyncingOutbox = true;
    var anySynced = false;
    try {
      for (final pendingMsg in pendingMessages) {
        try {
          Map<String, dynamic> decodedMeta = const {};
          if (pendingMsg.metadataJson != null && pendingMsg.metadataJson!.isNotEmpty) {
            try {
              final raw = jsonDecode(pendingMsg.metadataJson!);
              if (raw is Map<String, dynamic>) decodedMeta = raw;
            } catch (_) {}
          }

          await _sendPayloadToRemote(
            roomId: pendingMsg.roomId,
            senderId: pendingMsg.senderId,
            text: pendingMsg.text,
            timeIso: pendingMsg.createdAt,
            typeStr: pendingMsg.type,
            clientId: pendingMsg.messageId,
            mediaUrl: pendingMsg.mediaUrl,
            fileName: pendingMsg.fileName,
            fileSize: pendingMsg.fileSize,
            linkTitle: pendingMsg.linkTitle,
            linkSubtitle: pendingMsg.linkSubtitle,
            linkTargetRoute: pendingMsg.linkTargetRoute,
            metadata: decodedMeta,
          );
          await _localDb.deleteChatMessage(pendingMsg.messageId);
          anySynced = true;
        } catch (e) {
          debugPrint('[ChatRepository] outbox retry deferred: $e');
        }
      }
      if (anySynced) {
        await _syncThreads(userId, flushOutbox: false);
      }
    } finally {
      _isSyncingOutbox = false;
    }
  }

  @override
  Future<void> sendMessage({
    required String threadId,
    required String text,
    MessageType type = MessageType.text,
    int voiceDurationSeconds = 0,
    String? audioDuration,
    List<double>? waveform,
    String? linkTitle,
    String? linkSubtitle,
    String? linkTargetRoute,
    ReplyData? replyTo,
    String? mediaUrl,
    String? localMediaPath,
    String? fileName,
    int? fileSize,
    PollData? pollData,
    ChatMessageMetadata? metadata,
  }) async {
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final userId = _supabase.auth.currentUser?.id ?? 'me';

    final tempId = 'msg_${now.millisecondsSinceEpoch}';
    final Map<String, dynamic> mergedMetadata = {
      if (metadata != null) ...metadata.toJson(),
    };
    if (voiceDurationSeconds > 0) {
      mergedMetadata['voiceDurationSeconds'] = voiceDurationSeconds;
    }
    if (waveform != null &&
        waveform.isNotEmpty &&
        !mergedMetadata.containsKey('waveform')) {
      mergedMetadata['waveform'] =
          waveform.map((v) => (v.clamp(0.0, 1.0) * 100).round()).toList();
    }
    if (replyTo != null) {
      mergedMetadata['replyTo'] = {
        'originalMessageId': replyTo.originalMessageId,
        'senderId': replyTo.senderId,
        'senderName': replyTo.senderName,
        'previewText': replyTo.previewText,
      };
    }
    if (pollData != null) {
      mergedMetadata['pollData'] = {
        'question': pollData.question,
        'isMultipleAnswers': pollData.isMultipleAnswers,
        'options': pollData.options
            .map(
              (o) => {
                'id': o.id,
                'title': o.title,
                'voterUserIds': o.voterUserIds,
              },
            )
            .toList(),
      };
    }
    final metadataStr =
        mergedMetadata.isNotEmpty ? jsonEncode(mergedMetadata) : null;

    final localMsg = LocalChatMessage(
      messageId: tempId,
      clientId: tempId,
      roomId: threadId,
      text: text,
      senderId: userId,
      createdAt: now.toIso8601String(),
      type: type.toString().split('.').last,
      isPending:
          userId != 'me' && threadId != 'ai_coach' && threadId != 'saved_messages',
      mediaUrl: mediaUrl,
      localMediaPath: localMediaPath,
      fileName: fileName,
      fileSize: fileSize,
      linkTitle: linkTitle,
      linkSubtitle: linkSubtitle,
      linkTargetRoute: linkTargetRoute,
      metadataJson: metadataStr,
    );

    // 1. Instantly record locally in Hive for zero-latency UI rendering
    await _localDb.putChatMessage(localMsg);

    // 2. Update local room last message metadata
    final existingRoom = _localDb.getChatRoom(threadId);
    if (existingRoom != null) {
      String resolvedName = existingRoom.name;
      String? resolvedHandle = existingRoom.userHandle;
      String? resolvedAvatar = existingRoom.avatarUrl;
      if ((resolvedName == 'Chat' || resolvedName == 'Direct Chat') &&
          existingRoom.otherUserId != null) {
        final cached = _localDb.getCachedProfile(existingRoom.otherUserId!);
        if (cached != null) {
          if (cached.name.trim().isNotEmpty) {
            resolvedName = cached.name.trim();
          } else if (cached.username != null && cached.username!.trim().isNotEmpty) {
            resolvedName = cached.username!.trim();
          }
          if (cached.username != null && cached.username!.trim().isNotEmpty) {
            resolvedHandle = cached.username!.trim();
          }
          if (cached.avatarUrl != null && cached.avatarUrl!.trim().isNotEmpty) {
            resolvedAvatar = cached.avatarUrl!.trim();
          }
        }
      }
      await _localDb.putChatRoom(_copyRoomWith(
          existingRoom,
          name: resolvedName,
          avatarUrl: resolvedAvatar,
          userHandle: resolvedHandle,
          lastMessageText: _lastMessagePreview(type, text, linkTitle),
          lastMessageTime: timeStr,
          unreadCount: 0,
        ),
      );
    } else {
      String fallbackName = 'Chat';
      final cachedProfile = _localDb.getCachedProfile(threadId);
      if (cachedProfile != null) {
        final pName = cachedProfile.name;
        final pUser = cachedProfile.username;
        fallbackName = pName.isNotEmpty
            ? pName
            : (pUser != null && pUser.isNotEmpty ? '@$pUser' : 'Chat');
      }
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: threadId,
          name: fallbackName,
          lastMessageText: _lastMessagePreview(type, text, linkTitle),
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
        ),
      );
    }

    // 2.5 Handle Saved Messages (self-chat) & Cortex AI Coach response
    if (threadId == 'saved_messages') {
      _notifyLocalChange(userId);
      return;
    }
    if (threadId == 'ai_coach') {
      _notifyLocalChange(userId);
      _handleCortexInteraction(text, userId);
      return;
    }

    // 3. Online transmission if authenticated (attempt directly so desktop
    //    connectivity_plus false-negatives never block message sending)
    if (userId != 'me') {
      try {
          final serverId = await _sendPayloadToRemote(
            roomId: threadId,
            senderId: userId,
            text: text,
            timeIso: now.toIso8601String(),
            typeStr: type.toString().split('.').last,
            clientId: tempId,
            mediaUrl: mediaUrl,
            localMediaPath: localMediaPath,
            fileName: fileName,
            fileSize: fileSize,
            linkTitle: linkTitle,
            linkSubtitle: linkSubtitle,
            linkTargetRoute: linkTargetRoute,
            metadata: mergedMetadata,
          );

          final resolvedId = serverId ?? tempId;

          // Atomically replace tempId with confirmed serverId (preserving clientId)
          // so ValueKey stays identical and only a single stream update fires.
          final confirmedMsg = LocalChatMessage(
            messageId: resolvedId,
            clientId: tempId,
            roomId: threadId,
            text: text,
            senderId: userId,
            createdAt: now.toIso8601String(),
            type: type.toString().split('.').last,
            isPending: false,
            mediaUrl: mediaUrl,
            localMediaPath: localMediaPath,
            fileName: fileName,
            fileSize: fileSize,
            linkTitle: linkTitle,
            linkSubtitle: linkSubtitle,
            linkTargetRoute: linkTargetRoute,
            metadataJson: metadataStr,
          );
          if (serverId != null && serverId != tempId) {
            await _localDb.replaceChatMessage(
              oldMessageId: tempId,
              newMessage: confirmedMsg,
            );
          } else {
            await _localDb.putChatMessage(confirmedMsg);
          }
        } catch (e) {
          debugPrint('[ChatRepository] online send failed: $e');
          await _localDb.putChatMessage(LocalChatMessage(
              messageId: tempId,
              roomId: threadId,
              text: text,
              senderId: userId,
              createdAt: now.toIso8601String(),
              type: type.toString().split('.').last,
              isPending: false,
              isFailed: true,
              mediaUrl: mediaUrl,
              fileName: fileName,
              fileSize: fileSize,
              linkTitle: linkTitle,
              linkSubtitle: linkSubtitle,
              linkTargetRoute: linkTargetRoute,
              metadataJson: metadataStr,
            ),
          );
          _notifyLocalChange(userId);
        }
    }
  }

  Future<void> _handleCortexInteraction(
    String userPrompt,
    String userId, {
    String? audioFilePath,
  }) async {
    _typingController.add({'ai_coach': true});
    try {
      final history = _localDb.allChatMessages
          .where((m) => m.roomId == 'ai_coach')
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      final now = DateTime.now();
      final replyId = 'cortex_${now.millisecondsSinceEpoch}';
      final createdAtIso = now.toIso8601String();

      final res = await _cortexService.generateResponse(
        history: history,
        userPrompt: userPrompt,
        coachingStyle: _localStorage.getCortexCoachingStyle(),
        audioFilePath: audioFilePath,
        onStreamChunk: (partial) {
          if (partial.isEmpty) return;
          _typingController.add({'ai_coach': false});
          _localDb.putChatMessage(LocalChatMessage(
              messageId: replyId,
              roomId: 'ai_coach',
              text: partial,
              senderId: 'cortex',
              createdAt: createdAtIso,
              type: 'text',
              isPending: true,
            ),
          );
          _notifyLocalChange(userId);
        },
      );

      final cortexMsg = LocalChatMessage(
        messageId: replyId,
        roomId: 'ai_coach',
        text: res.reply,
        senderId: 'cortex',
        createdAt: createdAtIso,
        type: 'text',
        isPending: false,
      );

      await _localDb.putChatMessage(cortexMsg);

      final timeStr = _formatMessageTime(now.toIso8601String());
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: 'ai_coach',
          name: 'Cortex - AI Guide',
          lastMessageText: res.reply,
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: true,
        ),
      );

      if (res.suggestions.isNotEmpty) {
        _cortexSuggestions.clear();
        _cortexSuggestions.addAll(res.suggestions);
      }

      _notifyLocalChange(userId);
    } catch (e) {
      debugPrint('[ChatRepository] Cortex interaction error: $e');
    } finally {
      _typingController.add({'ai_coach': false});
    }
  }

  @override
  Future<String> getOrCreateRoomForUser(String otherUserId) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    if (currentUserId == null || otherUserId.isEmpty || otherUserId == 'ai_coach') {
      return otherUserId;
    }

    try {
      final rpcRoomId = await _supabase.rpc(
        'create_chat_with_participants',
        params: {'p_other_user_id': otherUserId},
      );
      if (rpcRoomId is String && rpcRoomId.isNotEmpty) {
        return rpcRoomId;
      }
    } catch (e) {
      debugPrint('[ChatRepository] create_chat_with_participants RPC fallback: $e');
    }

    try {
      // 1. Query target user details for the room name/handle/avatar
      String otherName = 'Direct Chat';
      String? otherUsername;
      String? otherAvatar;
      final cachedProfile = _localDb.getCachedProfile(otherUserId);
      if (cachedProfile != null) {
        if (cachedProfile.name.trim().isNotEmpty) {
          otherName = cachedProfile.name.trim();
        } else if (cachedProfile.username != null &&
            cachedProfile.username!.trim().isNotEmpty) {
          otherName = cachedProfile.username!.trim();
        }
        otherUsername = cachedProfile.username?.trim();
        otherAvatar = cachedProfile.avatarUrl?.trim();
      }
      try {
        final profile = await _supabase
            .from('profiles')
            .select('name, username, avatar_url')
            .eq('id', otherUserId)
            .maybeSingle();
        if (profile != null) {
          final pName = (profile['name'] as String?)?.trim();
          final pUser = (profile['username'] as String?)?.trim();
          final pAvatar = (profile['avatar_url'] as String?)?.trim();
          if (pName != null && pName.isNotEmpty) {
            otherName = pName;
          } else if (pUser != null && pUser.isNotEmpty) {
            otherName = pUser;
          }
          if (pUser != null && pUser.isNotEmpty) {
            otherUsername = pUser;
          }
          if (pAvatar != null && pAvatar.isNotEmpty) {
            otherAvatar = pAvatar;
          }
        }
      } catch (e) {
        debugPrint('[ChatRepository] getOrCreateRoomForUser profile error: $e');
      }

      // 2. Check if 1:1 room already exists between both users
      final myRooms = await _supabase
          .from('chat_participants')
          .select('roomId')
          .eq('userId', currentUserId);

      final myRoomIds = (myRooms as List<dynamic>)
          .map((e) => e['roomId']?.toString())
          .whereType<String>()
          .toSet();

      final otherRooms = await _supabase
          .from('chat_participants')
          .select('roomId')
          .eq('userId', otherUserId);

      final otherRoomIds = (otherRooms as List<dynamic>)
          .map((e) => e['roomId']?.toString())
          .whereType<String>()
          .toSet();

      final sharedCandidates = myRoomIds.intersection(otherRoomIds).toList();
      if (sharedCandidates.isNotEmpty) {
        final dmRoom = await _supabase
            .from('chat_rooms')
            .select('id, lastMessageText, lastMessageTime')
            .inFilter('id', sharedCandidates)
            .eq('isGroup', false)
            .limit(1)
            .maybeSingle();
        if (dmRoom != null && dmRoom['id'] != null) {
          final existingId = dmRoom['id'] as String;
          final existingLocal = _localDb.getChatRoom(existingId);
          await _localDb.putChatRoom(LocalChatRoom(
              roomId: existingId,
              name: otherName,
              lastMessageText: existingLocal?.lastMessageText ??
                  (dmRoom['lastMessageText'] as String?) ??
                  '',
              lastMessageTime: existingLocal?.lastMessageTime ??
                  (dmRoom['lastMessageTime'] as String?) ??
                  'Now',
              unreadCount: existingLocal?.unreadCount ?? 0,
              isAiCoach: false,
              roomType: 'dm',
              avatarUrl: otherAvatar,
              userHandle: otherUsername,
              otherUserId: otherUserId,
            ),
          );
          _notifyLocalChange(currentUserId);
          return existingId;
        }
      }

      // 3. Create new 1:1 room
      final roomInsert = await _supabase
          .from('chat_rooms')
          .insert({
            'name': otherName,
            'avatarUrl': otherAvatar,
            'isGroup': false,
            'room_type': 'dm',
          })
          .select()
          .single();

      final newRoomId = roomInsert['id'] as String;

      // 4. Add both participants
      await _supabase.from('chat_participants').insert([
        {'roomId': newRoomId, 'userId': currentUserId},
        {'roomId': newRoomId, 'userId': otherUserId},
      ]);

      // 5. Cache locally in Hive with full DM metadata
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: newRoomId,
          name: otherName,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'dm',
          avatarUrl: otherAvatar,
          userHandle: otherUsername,
          otherUserId: otherUserId,
        ),
      );
      _notifyLocalChange(currentUserId);

      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] getOrCreateRoomForUser error: $e');
      return otherUserId;
    }
  }

  @override
  Future<String> getOrCreateContextRoom({
    required String contextId,
    required String title,
    required String roomType,
  }) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    final localRoomId = '${roomType}_$contextId';

    if (!_localDb.containsChatRoom(localRoomId)) {
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: localRoomId,
          name: title,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
          roomType: roomType,
        ),
      );
    }

    if (currentUserId == null) return localRoomId;

    try {
      final existing = await _supabase
          .from('chat_rooms')
          .select('id')
          .eq('handle', localRoomId)
          .maybeSingle();

      final String roomId;
      if (existing != null && existing['id'] != null) {
        roomId = existing['id'] as String;
      } else {
        final created = await _supabase
            .from('chat_rooms')
            .insert({
              'name': title,
              'isGroup': true,
              'room_type': roomType,
              'handle': localRoomId,
              'lastMessageText': '',
              'lastMessageTime': DateTime.now().toIso8601String(),
            })
            .select('id')
            .single();
        roomId = created['id'] as String;
      }

      await _supabase.from('chat_participants').upsert(
        {'roomId': roomId, 'userId': currentUserId},
        onConflict: 'roomId,userId',
      );

      await _localDb.deleteChatRoom(localRoomId);
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: roomId,
          name: title,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
          roomType: roomType,
        ),
      );

      return roomId;
    } catch (e) {
      debugPrint('[ChatRepository] getOrCreateContextRoom notice: $e');
      return localRoomId;
    }
  }

  @override
  Future<String> createGroupChat({
    required String name,
    required List<String> memberUserIds,
    String? avatarUrl,
  }) async {
    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null || currentUser.isAnonymous) {
      throw const ChatAuthenticationException();
    }
    final currentUserId = currentUser.id;
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final tempRoomId = 'grp_${now.millisecondsSinceEpoch}';

    // 1. Immediately cache in Drift so group appears with its avatar & no fake chat message
    await _localDb.putChatRoom(LocalChatRoom(
        roomId: tempRoomId,
        name: name,
        avatarUrl: avatarUrl,
        lastMessageText: '',
        lastMessageTime: timeStr,
        unreadCount: 0,
        isAiCoach: false,
        roomType: 'group',
        memberCount: memberUserIds.length + 1,
        currentUserRole: 'creator',
      ),
    );

    try {
      // 2. Insert into chat_rooms (with minimal-column fallback if schema differs)
      Map<String, dynamic> roomData;
      try {
        roomData = await _supabase
            .from('chat_rooms')
            .insert({
              'name': name,
              if (avatarUrl != null && avatarUrl.isNotEmpty)
                'avatarUrl': avatarUrl,
              'isGroup': true,
              'lastMessageText': 'Group created',
              'lastMessageTime': now.toIso8601String(),
            })
            .select()
            .single();
      } catch (_) {
        roomData = await _supabase
            .from('chat_rooms')
            .insert({'name': name, 'isGroup': true})
            .select()
            .single();
      }

      final newRoomId = roomData['id'] as String;

      // 3. Add creator FIRST so RLS is_chat_participant(roomId) passes when
      // inserting the remaining members in a separate statement.
      final allMembers = {currentUserId, ...memberUserIds};
      final otherMembers = allMembers.where((uid) => uid != currentUserId).toList();

      try {
        await _supabase.from('chat_participants').insert({
          'roomId': newRoomId,
          'userId': currentUserId,
          'role': 'creator',
        });
      } catch (_) {
        await _supabase.from('chat_participants').insert({
          'roomId': newRoomId,
          'userId': currentUserId,
        });
      }

      if (otherMembers.isNotEmpty) {
        final otherRowsWithRole = otherMembers
            .map((uid) => {
                  'roomId': newRoomId,
                  'userId': uid,
                  'role': 'member',
                })
            .toList();
        try {
          await _supabase.from('chat_participants').insert(otherRowsWithRole);
        } catch (_) {
          final fallbackRows = otherMembers
              .map((uid) => {'roomId': newRoomId, 'userId': uid})
              .toList();
          await _supabase.from('chat_participants').insert(fallbackRows);
        }
      }

      // 4. Update local Drift DB with real UUID & avatarUrl, then notify UI
      await _localDb.deleteChatRoom(tempRoomId);
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: newRoomId,
          name: name,
          avatarUrl: avatarUrl,
          lastMessageText: '',
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'group',
          memberCount: allMembers.length,
          currentUserRole: 'creator',
        ),
      );
      _notifyLocalChange(currentUserId);

      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] createGroupChat remote notice: $e');
      await _localDb.deleteChatRoom(tempRoomId);
      _notifyLocalChange(currentUserId);
      rethrow;
    }
  }

  @override
  Future<String> createChannel({
    required String name,
    required String handle,
    String? description,
    String? avatarUrl,
  }) async {
    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null || currentUser.isAnonymous) {
      throw const ChatAuthenticationException();
    }
    final currentUserId = currentUser.id;
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final tempRoomId = 'chn_${now.millisecondsSinceEpoch}';

    // 1. Immediately cache in Drift with avatarUrl
    await _localDb.putChatRoom(LocalChatRoom(
        roomId: tempRoomId,
        name: name,
        avatarUrl: avatarUrl,
        lastMessageText: '',
        lastMessageTime: timeStr,
        unreadCount: 0,
        isAiCoach: false,
        roomType: 'channel',
        userHandle: handle,
        currentUserRole: 'creator',
      ),
    );

    try {
      final roomData = await _supabase
          .from('chat_rooms')
          .insert({
            'name': name,
            'avatarUrl': avatarUrl,
            'isGroup': false,
            'room_type': 'channel',
            'handle': handle,
            'description': description,
            'lastMessageText': 'Channel created',
            'lastMessageTime': now.toIso8601String(),
          })
          .select()
          .single();

      final newRoomId = roomData['id'] as String;

      try {
        await _supabase.from('chat_participants').insert({
          'roomId': newRoomId,
          'userId': currentUserId,
          'role': 'creator',
        });
      } catch (_) {
        await _supabase.from('chat_participants').insert({
          'roomId': newRoomId,
          'userId': currentUserId,
        });
      }

      await _localDb.deleteChatRoom(tempRoomId);
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: newRoomId,
          name: name,
          avatarUrl: avatarUrl,
          lastMessageText: '',
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'channel',
          userHandle: handle,
          memberCount: 1,
          currentUserRole: 'creator',
        ),
      );

      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] createChannel remote notice: $e');
      await _localDb.deleteChatRoom(tempRoomId);
      _notifyLocalChange(currentUserId);
      rethrow;
    }
  }

  @override
  Future<bool> checkHandleAvailability(String handle) async {
    final cleaned = ChatLinkConfig.normalizeHandle(handle);
    if (!ChatLinkConfig.isValidHandle(cleaned)) return false;

    try {
      final res = await _supabase.rpc(
        'is_chat_handle_available',
        params: {'p_handle': cleaned},
      );
      return res == true;
    } catch (e) {
      debugPrint('[ChatRepository] RPC handle check fallback: $e');
      try {
        final existing = await _supabase
            .from('chat_rooms')
            .select('id')
            .ilike('handle', cleaned)
            .maybeSingle();
        return existing == null;
      } catch (err) {
        debugPrint('[ChatRepository] Handle check error: $err');
        return false;
      }
    }
  }

  @override
  Future<String?> uploadContainerAvatar(String localPath) async {
    final imageFile = XFile(localPath);
    final Uint8List bytes;
    try {
      bytes = await imageFile.readAsBytes();
    } catch (e) {
      debugPrint('[ChatRepository] Could not read container avatar: $e');
      return null;
    }
    if (bytes.isEmpty) return null;

    // 1. Prefer Quest's signed Cloudinary uploader (avoids Supabase Storage RLS issues).
    try {
      final cloudUrl = await CloudinaryService(supabase: _supabase)
          .uploadMediaBytes(bytes, filename: imageFile.name);
      if (cloudUrl != null && cloudUrl.isNotEmpty) {
        return cloudUrl;
      }
    } catch (e) {
      debugPrint('[ChatRepository] Cloudinary avatar upload fallback: $e');
    }

    // 2. Fallback to Supabase Storage 'gallery' bucket.
    try {
      final userId = _supabase.auth.currentUser?.id ?? 'anon';
      final ext = imageFile.name.split('.').last.toLowerCase();
      final safeExt = ext == 'png' || ext == 'webp' ? ext : 'jpg';
      final objectPath =
          'chat_avatars/${userId}_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

      await _supabase.storage.from('gallery').uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(
              contentType: safeExt == 'png'
                  ? 'image/png'
                  : (safeExt == 'webp' ? 'image/webp' : 'image/jpeg'),
              upsert: true,
            ),
          );
      return _supabase.storage.from('gallery').getPublicUrl(objectPath);
    } catch (e) {
      debugPrint('[ChatRepository] uploadContainerAvatar error: $e');
      return null;
    }
  }

  @override
  Future<String> createContainer(ContainerCreationConfig config) async {
    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null || currentUser.isAnonymous) {
      throw const ChatAuthenticationException();
    }
    final currentUserId = currentUser.id;
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    String? uploadedAvatarUrl = config.avatarUrl;
    if (uploadedAvatarUrl == null &&
        config.avatarLocalPath != null &&
        config.avatarLocalPath!.isNotEmpty) {
      uploadedAvatarUrl = await uploadContainerAvatar(config.avatarLocalPath!);
      if (uploadedAvatarUrl == null || uploadedAvatarUrl.isEmpty) {
        throw const ChatAvatarUploadException();
      }
    }

    try {
      final rpcRes = await _supabase.rpc(
        'create_chat_container',
        params: config.toRpcParams(uploadedAvatarUrl: uploadedAvatarUrl),
      );
      final map = Map<String, dynamic>.from(rpcRes as Map);
      final newRoomId = map['room_id'] as String;
      final memberCount =
          (map['member_count'] as num?)?.toInt() ?? (config.initialMemberIds.length + 1);
      final createdLabel = config.type == ContainerType.channel
          ? 'Channel created'
          : (config.type == ContainerType.forum
              ? 'Forum created'
              : 'Group created');

      await _localDb.putChatRoom(
        LocalChatRoom(
          roomId: newRoomId,
          name: config.title.trim(),
          avatarUrl: uploadedAvatarUrl,
          lastMessageText: createdLabel,
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
          roomType: config.type.dbValue,
          userHandle: config.isPublic ? config.handle : null,
          memberCount: memberCount,
          currentUserRole: 'creator',
        ),
      );
      _notifyLocalChange(currentUserId);
      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] create_chat_container fallback: $e');
      if (config.type == ContainerType.channel) {
        return createChannel(
          name: config.title.trim(),
          handle: config.handle ??
              'channel_${now.millisecondsSinceEpoch.toString().substring(7)}',
          description: config.description,
          avatarUrl: uploadedAvatarUrl,
        );
      }
      return createGroupChat(
        name: config.title.trim(),
        memberUserIds: config.initialMemberIds,
        avatarUrl: uploadedAvatarUrl,
      );
    }
  }

  @override
  Future<void> sendVoiceNote(
    String threadId, {
    int durationSeconds = 5,
    String? filePath,
    List<double>? waveform,
  }) async {
    final safeSeconds = durationSeconds < 1 ? 1 : durationSeconds;
    final mins = safeSeconds ~/ 60;
    final secs = (safeSeconds % 60).toString().padLeft(2, '0');
    final formatted = '$mins:$secs';

    // Cortex AI Coach: persist local voice note and send .m4a directly to Gemini multimodal
    if (threadId == 'ai_coach') {
      final now = DateTime.now();
      final userId = _supabase.auth.currentUser?.id ?? 'me';
      final msgId = 'vn_cortex_${now.millisecondsSinceEpoch}';
      final metaJson = ChatMessageMetadata(waveform: waveform).toJsonString();
      await _localDb.putChatMessage(
        LocalChatMessage(
          messageId: msgId,
          roomId: 'ai_coach',
          text: 'Voice note ($formatted)',
          senderId: userId,
          createdAt: now.toIso8601String(),
          type: MessageType.voiceNote.name,
          isPending: false,
          mediaUrl: filePath,
          localMediaPath: filePath,
          metadataJson: metaJson,
        ),
      );
      _notifyLocalChange(userId);
      await _handleCortexInteraction(
        'Voice note ($formatted)',
        userId,
        audioFilePath: filePath,
      );
      return;
    }

    final now = DateTime.now();
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    final tempId = 'vn_${now.millisecondsSinceEpoch}';

    int? fileSizeBytes;
    File? localFile;
    if (filePath != null && filePath.isNotEmpty && !kIsWeb) {
      final candidate = File(filePath);
      if (await candidate.exists()) {
        localFile = candidate;
        fileSizeBytes = await candidate.length();
      }
    }

    final voiceMeta = <String, dynamic>{
      'voiceDurationSeconds': safeSeconds,
      if (waveform != null && waveform.isNotEmpty)
        'waveform':
            waveform.map((v) => (v.clamp(0.0, 1.0) * 100).round()).toList(),
    };
    final voiceMetaStr = jsonEncode(voiceMeta);

    // 1. Optimistic local-first persist so the voice note appears & plays
    //    instantly from the local cached file while uploading in the background.
    await _localDb.putChatMessage(
      LocalChatMessage(
        messageId: tempId,
        roomId: threadId,
        text: 'Voice note ($formatted)',
        senderId: userId,
        createdAt: now.toIso8601String(),
        type: MessageType.voiceNote.name,
        isPending: true,
        localMediaPath: filePath,
        fileSize: fileSizeBytes,
        metadataJson: voiceMetaStr,
      ),
    );
    _notifyLocalChange(userId);

    // 2. Upload local cached file to Cloudinary
    String? uploadedUrl;
    if (localFile != null) {
      try {
        uploadedUrl = await CloudinaryService().uploadMedia(
          localFile,
          isVideo: true,
        );
      } catch (e) {
        debugPrint('[ChatRepository] Cloudinary voice note upload error: $e');
      }
    }

    // Never leak an un-uploaded local temp path as a remote mediaUrl to the peer.
    if (filePath != null && filePath.isNotEmpty && uploadedUrl == null) {
      await _localDb.putChatMessage(
        LocalChatMessage(
          messageId: tempId,
          roomId: threadId,
          text: 'Voice note ($formatted)',
          senderId: userId,
          createdAt: now.toIso8601String(),
          type: MessageType.voiceNote.name,
          isPending: false,
          isFailed: true,
          localMediaPath: filePath,
          fileSize: fileSizeBytes,
          metadataJson: voiceMetaStr,
        ),
      );
      _notifyLocalChange(userId);
      return;
    }

    await _localDb.deleteChatMessage(tempId);
    await sendMessage(
      threadId: threadId,
      text: 'Voice note ($formatted)',
      type: MessageType.voiceNote,
      mediaUrl: uploadedUrl,
      localMediaPath: filePath,
      fileSize: fileSizeBytes,
      voiceDurationSeconds: safeSeconds,
      audioDuration: formatted,
      waveform: waveform,
    );
  }

  @override
  Future<void> markThreadRead(String threadId) async {
    await _localStorage.setThreadUnread(threadId, false);
    final existingRoom = _localDb.getChatRoom(threadId);
    if (existingRoom != null && existingRoom.unreadCount > 0) {
      await _localDb.putChatRoom(_copyRoomWith(existingRoom, unreadCount: 0),
      );
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
    if (userId != 'me') {
      try {
        await _supabase.rpc('mark_chat_read', params: {'p_room_id': threadId});
      } catch (_) {
        try {
          await _supabase
              .from('chat_participants')
              .update({'lastReadAt': DateTime.now().toIso8601String()})
              .eq('roomId', threadId)
              .eq('userId', userId);
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> markThreadUnread(String threadId) async {
    await _localStorage.setThreadUnread(threadId, true);
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> togglePinThread(String threadId) async {
    final isPinned = _localStorage.getPinnedThreadIds().contains(threadId);
    await _localStorage.setThreadPinned(threadId, !isPinned);
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> toggleMuteThread(String threadId) async {
    final nextMuted = !_localStorage.getMutedThreadIds().contains(threadId);
    await _localStorage.setThreadMuted(threadId, nextMuted);
    final userId =
        _currentUserIdOverride?.call() ?? _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me' && threadId != 'ai_coach') {
      try {
        if (_remoteMuteSyncOverride != null) {
          await _remoteMuteSyncOverride(threadId, userId, nextMuted);
        } else {
          await _supabase
              .from('chat_participants')
              .update({'is_muted': nextMuted})
              .eq('roomId', threadId)
              .eq('userId', userId);
        }
      } catch (e) {
        debugPrint('[ChatRepository] toggleMuteThread remote sync deferred: $e');
      }
    }
  }

  @override
  Future<void> toggleArchiveThread(String threadId) async {
    final existing = _localDb.getChatRoom(threadId);
    final currentlyArchived = (existing?.isArchived ?? false) ||
        _localStorage.getArchivedThreadIds().contains(threadId);
    final nextArchived = !currentlyArchived;

    await _localStorage.setThreadArchived(threadId, nextArchived);
    if (existing != null) {
      await _localDb.putChatRoom(_copyRoomWith(existing, isArchived: nextArchived),
      );
    }

    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me' && threadId != 'ai_coach') {
      try {
        await _supabase
            .from('chat_participants')
            .update({'is_archived': nextArchived})
            .eq('roomId', threadId)
            .eq('userId', userId);
      } catch (_) {}
    }
  }

  @override
  Future<void> saveDraft(String threadId, String text) async {
    if (threadId.isEmpty) return;
    final existing = _localDb.getChatRoom(threadId);
    if (existing == null) return;
    final trimmed = text.trim();
    final nextDraft = trimmed.isEmpty ? null : text;
    if (existing.draftText == nextDraft) return;
    await _localDb.putChatRoom(_copyRoomWith(
        existing,
        draftText: nextDraft,
        clearDraft: nextDraft == null,
      ),
    );
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  String _lastMessagePreview(
    MessageType type,
    String text,
    String? linkTitle,
  ) {
    if (text.isNotEmpty) return text;
    switch (type) {
      case MessageType.image:
        return '📷 Photo';
      case MessageType.video:
        return '🎥 Video';
      case MessageType.gif:
        return '🎬 GIF';
      case MessageType.sticker:
        return '✨ Sticker';
      case MessageType.linkPreview:
        return '🔗 ${linkTitle?.isNotEmpty == true ? linkTitle : 'Shared post'}';
      default:
        return 'Voice note';
    }
  }

  @override
  Future<void> retryMessage({
    required String threadId,
    required String messageId,
  }) async {
    final existing = _localDb.getChatMessage(messageId);
    if (existing == null) return;
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    if (userId == 'me' || threadId == 'ai_coach') return;

    await _localDb.putChatMessage(LocalChatMessage(
        messageId: existing.messageId,
        roomId: existing.roomId,
        text: existing.text,
        senderId: existing.senderId,
        createdAt: existing.createdAt,
        type: existing.type,
        isPending: true,
        isFailed: false,
        mediaUrl: existing.mediaUrl,
        fileName: existing.fileName,
        fileSize: existing.fileSize,
        linkTitle: existing.linkTitle,
        linkSubtitle: existing.linkSubtitle,
        linkTargetRoute: existing.linkTargetRoute,
        metadataJson: existing.metadataJson,
      ),
    );
    _notifyLocalChange(userId);

    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) return;

    Map<String, dynamic> decodedMeta = const {};
    if (existing.metadataJson != null && existing.metadataJson!.isNotEmpty) {
      try {
        final raw = jsonDecode(existing.metadataJson!);
        if (raw is Map<String, dynamic>) decodedMeta = raw;
      } catch (_) {}
    }

    try {
      final serverId = await _sendPayloadToRemote(
        roomId: existing.roomId,
        senderId: userId,
        text: existing.text,
        timeIso: existing.createdAt,
        typeStr: existing.type,
        clientId: existing.messageId,
        mediaUrl: existing.mediaUrl,
        fileName: existing.fileName,
        fileSize: existing.fileSize,
        linkTitle: existing.linkTitle,
        linkSubtitle: existing.linkSubtitle,
        linkTargetRoute: existing.linkTargetRoute,
        metadata: decodedMeta,
      );

      final resolvedId = serverId ?? existing.messageId;
      if (serverId != null && serverId != existing.messageId) {
        await _localDb.deleteChatMessage(existing.messageId);
      }
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: resolvedId,
          roomId: existing.roomId,
          text: existing.text,
          senderId: userId,
          createdAt: existing.createdAt,
          type: existing.type,
          isPending: false,
          isFailed: false,
          mediaUrl: existing.mediaUrl,
          fileName: existing.fileName,
          fileSize: existing.fileSize,
          linkTitle: existing.linkTitle,
          linkSubtitle: existing.linkSubtitle,
          linkTargetRoute: existing.linkTargetRoute,
          metadataJson: existing.metadataJson,
        ),
      );
      _notifyLocalChange(userId);
    } catch (e) {
      debugPrint('[ChatRepository] retryMessage failed: $e');
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: existing.messageId,
          roomId: existing.roomId,
          text: existing.text,
          senderId: existing.senderId,
          createdAt: existing.createdAt,
          type: existing.type,
          isPending: false,
          isFailed: true,
          mediaUrl: existing.mediaUrl,
          fileName: existing.fileName,
          fileSize: existing.fileSize,
          linkTitle: existing.linkTitle,
          linkSubtitle: existing.linkSubtitle,
          linkTargetRoute: existing.linkTargetRoute,
          metadataJson: existing.metadataJson,
        ),
      );
      _notifyLocalChange(userId);
    }
  }

  @override
  Future<void> deleteThread(String threadId) async {
    await _localDb.deleteChatRoom(threadId);
    final toDelete = _localDb.allChatMessages
        .where((m) => m.roomId == threadId)
        .map((m) => m.messageId)
        .toList();
    for (final id in toDelete) {
      await _localDb.deleteChatMessage(id);
    }
    await _localStorage.setThreadPinned(threadId, false);
    await _localStorage.setThreadMuted(threadId, false);
    await _localStorage.setThreadUnread(threadId, false);
    await _localStorage.setThreadArchived(threadId, false);

    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me') {
      try {
        await _supabase
            .from('chat_participants')
            .delete()
            .eq('roomId', threadId)
            .eq('userId', userId);
      } catch (_) {}
    }
  }

  @override
  Future<void> clearHistory(String threadId) async {
    final toDelete = _localDb.allChatMessages
        .where((m) => m.roomId == threadId)
        .map((m) => m.messageId)
        .toList();
    for (final id in toDelete) {
      await _localDb.deleteChatMessage(id);
    }
    if (threadId == 'ai_coach') {
      final now = DateTime.now();
      final welcomeTime = _formatMessageTime(now.toIso8601String());
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: 'ai_coach',
          name: 'Cortex - AI Guide',
          lastMessageText: 'I am Cortex, your personal guide and coach.',
          lastMessageTime: welcomeTime,
          unreadCount: 0,
          isAiCoach: true,
        ),
      );
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: 'cortex_welcome',
          roomId: 'ai_coach',
          text: 'Greetings, Explorer. I am Cortex—your personal guide and high-performance coach within Quest. Whether you need strategy for conquering habits, designing your daily routine, analyzing challenges, or unlocking momentum, I am with you.',
          senderId: 'cortex',
          createdAt: now.toIso8601String(),
          type: 'text',
          isPending: false,
        ),
      );
      _cortexSuggestions
        ..clear()
        ..addAll(const [
          'How do I set goals?',
          'What is Quest?',
          'Help with daily habits',
        ]);
    } else {
      final existingRoom = _localDb.getChatRoom(threadId);
      if (existingRoom != null) {
        await _localDb.putChatRoom(_copyRoomWith(
            existingRoom,
            lastMessageText: '',
            lastMessageTime: '',
            unreadCount: 0,
          ),
        );
      }
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> editMessage({
    required String threadId,
    required String messageId,
    required String newText,
  }) async {
    final existing = _localDb.getChatMessage(messageId);
    if (existing != null) {
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: existing.messageId,
          roomId: existing.roomId,
          text: newText,
          senderId: existing.senderId,
          createdAt: existing.createdAt,
          type: existing.type,
          isPending: existing.isPending,
          mediaUrl: existing.mediaUrl,
          fileName: existing.fileName,
          fileSize: existing.fileSize,
          linkTitle: existing.linkTitle,
          linkSubtitle: existing.linkSubtitle,
          linkTargetRoute: existing.linkTargetRoute,
          metadataJson: existing.metadataJson,
        ),
      );
    }
    final existingRoom = _localDb.getChatRoom(threadId);
    if (existingRoom != null) {
      await _localDb.putChatRoom(_copyRoomWith(existingRoom, lastMessageText: newText),
      );
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me') {
      try {
        await _supabase
            .from('chat_messages')
            .update({'text': newText})
            .eq('id', messageId);
      } catch (_) {}
    }
  }

  @override
  Future<void> createChatRoom(String otherUserId) async {
    await getOrCreateRoomForUser(otherUserId);
  }

  Future<void> _updateMessageMetadata(
    String messageId,
    Map<String, dynamic> Function(Map<String, dynamic> current) updater,
  ) async {
    final existing = _localDb.getChatMessage(messageId);
    if (existing == null) return;
    Map<String, dynamic> currentMeta = {};
    if (existing.metadataJson != null && existing.metadataJson!.isNotEmpty) {
      try {
        currentMeta = Map<String, dynamic>.from(
          jsonDecode(existing.metadataJson!) as Map,
        );
      } catch (_) {}
    }
    final nextMeta = updater(currentMeta);
    final encoded = jsonEncode(nextMeta);
    await _localDb.putChatMessage(LocalChatMessage(
        messageId: existing.messageId,
        roomId: existing.roomId,
        text: existing.text,
        senderId: existing.senderId,
        createdAt: existing.createdAt,
        type: existing.type,
        isPending: existing.isPending,
        mediaUrl: existing.mediaUrl,
        fileName: existing.fileName,
        fileSize: existing.fileSize,
        linkTitle: existing.linkTitle,
        linkSubtitle: existing.linkSubtitle,
        linkTargetRoute: existing.linkTargetRoute,
        metadataJson: encoded,
      ),
    );
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
    if (userId != 'me') {
      try {
        await _supabase
            .from('chat_messages')
            .update({'metadata': nextMeta})
            .eq('id', messageId);
      } catch (_) {}
    }
  }

  @override
  Future<void> toggleReaction({
    required String threadId,
    required String messageId,
    required String emoji,
  }) async {
    final currentUserId = _supabase.auth.currentUser?.id ?? 'me';
    await _updateMessageMetadata(messageId, (meta) {
      final list = List<Map<String, dynamic>>.from(
        (meta['reactions'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)),
      );
      final idx = list.indexWhere((r) => r['emoji'] == emoji);
      if (idx == -1) {
        list.add({
          'emoji': emoji,
          'userIds': [currentUserId],
          'count': 1,
          'isReactedByMe': true,
        });
      } else {
        final userIds = List<String>.from(
          (list[idx]['userIds'] as List<dynamic>? ?? const [])
              .map((e) => e.toString()),
        );
        final reacted = userIds.contains(currentUserId) ||
            list[idx]['isReactedByMe'] == true;
        if (reacted) {
          userIds.remove(currentUserId);
          final nextCount =
              userIds.isNotEmpty ? userIds.length : ((list[idx]['count'] as num?)?.toInt() ?? 1) - 1;
          if (nextCount <= 0) {
            list.removeAt(idx);
          } else {
            list[idx] = {
              'emoji': emoji,
              'userIds': userIds,
              'count': nextCount,
              'isReactedByMe': false,
            };
          }
        } else {
          if (!userIds.contains(currentUserId)) userIds.add(currentUserId);
          final nextCount = userIds.length > ((list[idx]['count'] as num?)?.toInt() ?? 0)
              ? userIds.length
              : ((list[idx]['count'] as num?)?.toInt() ?? 0) + 1;
          list[idx] = {
            'emoji': emoji,
            'userIds': userIds,
            'count': nextCount,
            'isReactedByMe': true,
          };
        }
      }
      return {...meta, 'reactions': list};
    });
  }

  @override
  Future<void> votePoll({
    required String threadId,
    required String messageId,
    required String optionId,
  }) async {
    await _updateMessageMetadata(messageId, (meta) {
      final rawPoll = meta['pollData'];
      if (rawPoll is! Map) return meta;
      final poll = Map<String, dynamic>.from(rawPoll);
      final options = List<Map<String, dynamic>>.from(
        (poll['options'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)),
      );
      for (var i = 0; i < options.length; i++) {
        final opt = options[i];
        final isTarget = opt['id'] == optionId;
        final wasVoted = opt['isVotedByMe'] == true;
        final votes = (opt['votes'] as num?)?.toInt() ?? 0;
        if (isTarget && !wasVoted) {
          options[i] = {...opt, 'votes': votes + 1, 'isVotedByMe': true};
        } else if (!isTarget && wasVoted && poll['isMultipleChoice'] != true) {
          options[i] = {
            ...opt,
            'votes': votes > 0 ? votes - 1 : 0,
            'isVotedByMe': false,
          };
        }
      }
      poll['options'] = options;
      return {...meta, 'pollData': poll};
    });
  }

  @override
  Future<void> pinMessage({
    required String threadId,
    required String messageId,
  }) async {
    await _updateMessageMetadata(messageId, (meta) {
      final currentlyPinned = meta['isPinned'] == true;
      return {...meta, 'isPinned': !currentlyPinned};
    });
  }

  @override
  Future<void> deleteMessage({
    required String threadId,
    required String messageId,
    bool forEveryone = false,
  }) async {
    await _localDb.deleteChatMessage(messageId);
    if (!forEveryone) {
      await _localStorage.addHiddenMessageId(messageId);
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (forEveryone && userId != 'me') {
      try {
        await _supabase
            .from('chat_messages')
            .delete()
            .eq('id', messageId);
      } catch (_) {}
    }
  }
  void _notifyIncomingChatIfNeeded(
    Map<String, dynamic> row, {
    required String currentUserId,
  }) {
    final roomId = (row['roomId'] ?? row['room_id'])?.toString();
    final senderId = (row['senderId'] ?? row['sender_id'])?.toString();
    if (roomId == null || senderId == null || senderId == currentUserId) {
      return;
    }
    if (roomId == _activeRoomId) return;

    final mutedIds = _localStorage.getMutedThreadIds();
    if (mutedIds.contains(roomId)) return;

    final room = _localDb.getChatRoom(roomId);
    final profile = _localDb.getCachedProfile(senderId);
    final senderName = (profile != null && profile.name.trim().isNotEmpty)
        ? profile.name.trim()
        : (room != null && room.name.trim().isNotEmpty
            ? room.name.trim()
            : 'New Message');

    final type = row['type']?.toString() ?? 'text';
    final rawText = (row['text']?.toString() ?? '').trim();
    final preview = rawText.isNotEmpty
        ? rawText
        : (type == 'image'
            ? 'Sent a photo'
            : type == 'video'
                ? 'Sent a video'
                : type == 'voiceNote' || type == 'voice'
                    ? 'Sent a voice note'
                    : type == 'poll'
                        ? 'Created a poll'
                        : 'Sent a message');

    unawaited(
      AppNotificationService().showChatMessage(
        roomId: roomId,
        senderName: senderName,
        preview: preview,
      ),
    );
  }

  @override
  Future<void> openRoom(String roomId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || roomId == 'ai_coach') return;

    _activeRoomId = roomId;
    await markThreadRead(roomId);
    unawaited(AppNotificationService().cancelChatNotification(roomId));

    _roomChannel?.unsubscribe();
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(roomId);
    if (!isUuid) return;

    try {
      final peerRows = await _supabase
          .from('chat_participants')
          .select('userId, lastReadAt')
          .eq('roomId', roomId)
          .neq('userId', userId)
          .order('lastReadAt', ascending: false)
          .limit(1);
      final peerPart = peerRows.isNotEmpty
          ? peerRows.first
          : null;
      final rawLastRead = peerPart?['lastReadAt'] as String?;
      if (rawLastRead != null) {
        final parsed = DateTime.tryParse(rawLastRead);
        if (parsed != null) {
          _peerLastReadByRoom[roomId] = parsed;
          _notifyLocalChange(userId);
        }
      }
    } catch (_) {}

    // Fetch latest messages for this room immediately on open so any messages
    // sent before Realtime subscribed appear without restarting the app.
    unawaited(_fetchLatestRoomMessages(roomId, userId));

    final channel = _supabase.channel('room_live_$roomId');
    _roomChannel = channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'roomId',
            value: roomId,
          ),
          callback: (payload) async {
            if (payload.eventType == PostgresChangeEvent.delete) {
              final deletedId = payload.oldRecord['id']?.toString();
              if (deletedId != null) {
                await _localDb.deleteChatMessage(deletedId);
                _notifyLocalChange(userId);
              }
              return;
            }

            final m = payload.newRecord;
            final serverId = m['id']?.toString();
            if (serverId == null) return;
            final clientId = m['client_id']?.toString();
            LocalChatMessage? existingLocal;
            if (clientId != null && clientId.isNotEmpty) {
              existingLocal = _localDb.getChatMessage(clientId);
            }
            existingLocal ??= _localDb.getChatMessage(serverId);

            final meta = m['metadata'];
            final localMsg = LocalChatMessage(
              messageId: serverId,
              clientId: (clientId != null && clientId.isNotEmpty)
                  ? clientId
                  : existingLocal?.clientId,
              roomId: roomId,
              text: (m['text'] ?? '') as String,
              senderId: (m['senderId'] ?? '') as String,
              createdAt: (m['createdAt'] ?? m['time'] ?? '') as String,
              type: (m['type'] ?? 'text') as String,
              isPending: false,
              mediaUrl: m['media_url'] as String?,
              localMediaPath: existingLocal?.localMediaPath,
              mediaSha256: existingLocal?.mediaSha256,
              transferStatus: existingLocal?.transferStatus ?? 0,
              fileName: m['file_name'] as String?,
              fileSize: (m['file_size'] as num?)?.toInt(),
              linkTitle: m['linkTitle'] as String?,
              linkSubtitle: m['linkSubtitle'] as String?,
              linkTargetRoute: m['linkTargetRoute'] as String?,
              metadataJson: meta is Map
                  ? jsonEncode(meta)
                  : (meta is String ? meta : null),
            );
            if (clientId != null &&
                clientId.isNotEmpty &&
                clientId != serverId) {
              await _localDb.replaceChatMessage(
                oldMessageId: clientId,
                newMessage: localMsg,
              );
            } else {
              await _localDb.putChatMessage(localMsg);
            }
            final existingRoom = _localDb.getChatRoom(roomId);
            if (existingRoom != null) {
              await _localDb.putChatRoom(_copyRoomWith(
                  existingRoom,
                  lastMessageText: localMsg.text,
                  lastMessageTime: localMsg.createdAt,
                  unreadCount: _activeRoomId == roomId
                      ? 0
                      : existingRoom.unreadCount +
                          (localMsg.senderId != userId ? 1 : 0),
                ),
              );
            }
            if (localMsg.senderId != userId && _activeRoomId == roomId) {
              unawaited(markThreadRead(roomId));
            }
            _notifyLocalChange(userId);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'chat_participants',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'roomId',
            value: roomId,
          ),
          callback: (payload) {
            final row = payload.newRecord;
            if (row['userId'] == userId) return;
            final rawLastRead = row['lastReadAt'] as String?;
            if (rawLastRead != null) {
              final parsed = DateTime.tryParse(rawLastRead);
              if (parsed != null) {
                _peerLastReadByRoom[roomId] = parsed;
                _notifyLocalChange(userId);
              }
            }
          },
        )
        .onPresenceSync((_) {
          final state = channel.presenceState();
          bool peerPresent = false;
          final typingIds = <String>{};
          for (final entry in state) {
            for (final presence in entry.presences) {
              final uid = presence.payload['user_id']?.toString();
              if (uid != null && uid != userId) {
                peerPresent = true;
                if (presence.payload['typing'] == true) {
                  typingIds.add(uid);
                }
              }
            }
          }
          _peerPresentByRoom[roomId] = peerPresent;
          _typingUsersByRoom[roomId] = typingIds;
          if (!_typingController.isClosed) {
            _typingController.add({roomId: typingIds.isNotEmpty});
          }
          _notifyLocalChange(userId);
        })
        .subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(
              channel.track({
                'user_id': userId,
                'status': 'viewing',
                'typing': false,
              }),
            );
          }
        });
  }

  Future<void> _fetchLatestRoomMessages(String roomId, String userId) async {
    try {
      final rows = await _supabase
          .from('chat_messages')
          .select()
          .eq('roomId', roomId)
          .order('createdAt', ascending: false)
          .limit(50);

      for (final m in rows) {
        final serverId = m['id'] as String;
        final clientId = m['client_id'] as String?;
        if (clientId != null && clientId.isNotEmpty) {
          await _localDb.deleteChatMessage(clientId);
        }
        final meta = m['metadata'];
        await _localDb.putChatMessage(LocalChatMessage(
            messageId: serverId,
            roomId: roomId,
            text: (m['text'] ?? '') as String,
            senderId: (m['senderId'] ?? '') as String,
            createdAt: (m['createdAt'] ?? m['time'] ?? '') as String,
            type: (m['type'] ?? 'text') as String,
            isPending: false,
            mediaUrl: m['media_url'] as String?,
            fileName: m['file_name'] as String?,
            fileSize: (m['file_size'] as num?)?.toInt(),
            linkTitle: m['linkTitle'] as String?,
            linkSubtitle: m['linkSubtitle'] as String?,
            linkTargetRoute: m['linkTargetRoute'] as String?,
            metadataJson: meta is Map
                ? jsonEncode(meta)
                : (meta is String ? meta : null),
          ),
        );
      }
      if (rows.isNotEmpty) {
        _notifyLocalChange(userId);
      }
    } catch (e) {
      debugPrint('[ChatRepository] _fetchLatestRoomMessages error: $e');
    }
  }

  @override
  Future<void> closeRoom(String roomId) async {
    if (_activeRoomId == roomId) {
      _activeRoomId = null;
    }
    _typingUsersByRoom.remove(roomId);
    await _roomChannel?.unsubscribe();
    _roomChannel = null;
  }

  @override
  Future<bool> loadOlderMessages(String roomId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || roomId == 'ai_coach') return false;

    final existing = _localDb.allChatMessages
        .where((m) => m.roomId == roomId)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (existing.isEmpty) return false;

    final oldestIso = existing.first.createdAt;
    try {
      final rows = await _supabase
          .from('chat_messages')
          .select()
          .eq('roomId', roomId)
          .lt('createdAt', oldestIso)
          .order('createdAt', ascending: false)
          .limit(50);

      for (final m in rows) {
        final serverId = m['id'] as String;
        final meta = m['metadata'];
        await _localDb.putChatMessage(LocalChatMessage(
            messageId: serverId,
            roomId: roomId,
            text: (m['text'] ?? '') as String,
            senderId: (m['senderId'] ?? '') as String,
            createdAt: (m['createdAt'] ?? m['time'] ?? '') as String,
            type: (m['type'] ?? 'text') as String,
            isPending: false,
            mediaUrl: m['media_url'] as String?,
            fileName: m['file_name'] as String?,
            fileSize: (m['file_size'] as num?)?.toInt(),
            linkTitle: m['linkTitle'] as String?,
            linkSubtitle: m['linkSubtitle'] as String?,
            linkTargetRoute: m['linkTargetRoute'] as String?,
            metadataJson: meta is Map
                ? jsonEncode(meta)
                : (meta is String ? meta : null),
          ),
        );
      }
      if (rows.isNotEmpty) {
        _notifyLocalChange(userId);
      }
      return rows.length >= 50;
    } catch (e) {
      debugPrint('[ChatRepository] loadOlderMessages error: $e');
      return false;
    }
  }

  @override
  Future<void> setTyping(String roomId, bool isTyping) async {
    final userId = _supabase.auth.currentUser?.id;
    final channel = _roomChannel;
    if (userId == null || channel == null || _activeRoomId != roomId) return;
    try {
      await channel.track({
        'user_id': userId,
        'status': 'viewing',
        'typing': isTyping,
      });
    } catch (_) {}
  }

  @override
  Stream<bool> isPeerTypingStream(String roomId) async* {
    yield _typingUsersByRoom[roomId]?.isNotEmpty ?? false;
    await for (final map in _typingController.stream) {
      if (map.containsKey(roomId)) {
        yield map[roomId]!;
      }
    }
  }

  @override
  Future<List<RoomParticipant>> getRoomParticipants(String roomId) async {
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(roomId);
    if (!isUuid) return const [];

    try {
      List<dynamic> rows;
      try {
        rows = await _supabase
            .from('chat_participants')
            .select('userId, role')
            .eq('roomId', roomId);
      } catch (_) {
        rows = await _supabase
            .from('chat_participants')
            .select('userId')
            .eq('roomId', roomId);
      }

      final participantRows = rows.cast<Map<String, dynamic>>();
      final userIds = participantRows
          .map((r) => r['userId']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      if (userIds.isEmpty) return const [];

      final profiles = await _supabase
          .from('profiles')
          .select('id, name, username, avatar_url')
          .inFilter('id', userIds);

      final profileMap = <String, Map<String, dynamic>>{
        for (final p in (profiles as List).cast<Map<String, dynamic>>())
          if (p['id'] != null) p['id'].toString(): p,
      };

      final result = <RoomParticipant>[];
      for (final row in participantRows) {
        final uid = row['userId']?.toString() ?? '';
        if (uid.isEmpty) continue;
        final profile = profileMap[uid];
        final rawName = profile?['name'] as String?;
        final rawUsername = profile?['username'] as String?;
        final displayName = (rawName != null && rawName.trim().isNotEmpty)
            ? rawName.trim()
            : ((rawUsername != null && rawUsername.trim().isNotEmpty)
                ? rawUsername.trim()
                : 'Explorer');

        result.add(
          RoomParticipant(
            userId: uid,
            name: displayName,
            username: rawUsername?.trim(),
            avatarUrl: profile?['avatar_url'] as String?,
            role: row['role'] as String?,
          ),
        );
      }
      return result;
    } catch (e) {
      debugPrint('[ChatRepository] getRoomParticipants error: $e');
      return const [];
    }
  }

  final List<ScheduledMessage> _localScheduledFallback = [];

  String _resolveUserId() =>
      _currentUserIdOverride?.call() ?? _supabase.auth.currentUser?.id ?? 'me';

  @override
  Future<ScheduledMessage> scheduleMessage({
    required String threadId,
    required String text,
    required DateTime scheduledAt,
    ReplyData? replyTo,
  }) async {
    final userId = _resolveUserId();
    final metadata = <String, dynamic>{};
    if (replyTo != null) {
      metadata['replyTo'] = replyTo.toJson();
    }

    if (userId != 'me' && threadId != 'ai_coach') {
      try {
        final row = await _supabase
            .from('scheduled_messages')
            .insert({
              'room_id': threadId,
              'sender_id': userId,
              'text': text,
              'type': 'text',
              'metadata': metadata,
              'scheduled_at': scheduledAt.toUtc().toIso8601String(),
              'status': 'pending',
            })
            .select()
            .single();
        return ScheduledMessage.fromJson(row);
      } catch (e) {
        debugPrint('[ChatRepository] scheduleMessage fallback: $e');
      }
    }

    final local = ScheduledMessage(
      id: 'sched_${DateTime.now().millisecondsSinceEpoch}',
      roomId: threadId,
      text: text,
      scheduledAt: scheduledAt,
      status: 'pending',
    );
    _localScheduledFallback.add(local);
    return local;
  }

  @override
  Future<List<ScheduledMessage>> getScheduledMessages(String threadId) async {
    final userId = _resolveUserId();
    if (userId != 'me' && threadId != 'ai_coach') {
      try {
        final rows = await _supabase
            .from('scheduled_messages')
            .select()
            .eq('room_id', threadId)
            .eq('sender_id', userId)
            .eq('status', 'pending')
            .order('scheduled_at', ascending: true);
        return (rows as List)
            .cast<Map<String, dynamic>>()
            .map(ScheduledMessage.fromJson)
            .toList();
      } catch (_) {}
    }
    return _localScheduledFallback
        .where((m) => m.roomId == threadId && m.status == 'pending')
        .toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  }

  @override
  Future<void> cancelScheduledMessage(String scheduledId) async {
    _localScheduledFallback.removeWhere((m) => m.id == scheduledId);
    final userId = _resolveUserId();
    if (userId != 'me' && !scheduledId.startsWith('sched_')) {
      try {
        await _supabase
            .from('scheduled_messages')
            .update({'status': 'cancelled'})
            .eq('id', scheduledId)
            .eq('sender_id', userId);
      } catch (_) {}
    }
  }

  @override
  List<CortexSessionSummary> getCortexSessions() {
    final histRooms = _localDb.allChatRooms
        .where((r) => r.roomId.startsWith('ai_coach_hist_'))
        .toList()
      ..sort((a, b) => b.roomId.compareTo(a.roomId));

    return histRooms.map((r) {
      final msgs = _localDb.allChatMessages
          .where((m) => m.roomId == r.roomId)
          .toList();
      return CortexSessionSummary(
        sessionId: r.roomId,
        title: r.name,
        preview: r.lastMessageText,
        timeLabel: r.lastMessageTime,
        messageCount: msgs.length,
      );
    }).toList();
  }

  @override
  Future<void> startNewCortexSession() async {
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    final currentMsgs = _localDb.allChatMessages
        .where((m) => m.roomId == 'ai_coach' && m.messageId != 'cortex_welcome')
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    if (currentMsgs.isNotEmpty) {
      final now = DateTime.now();
      final archiveId = 'ai_coach_hist_${now.millisecondsSinceEpoch}';
      final firstUser = currentMsgs.firstWhere(
        (m) => m.senderId != 'cortex' && m.senderId != 'cortex_bot',
        orElse: () => currentMsgs.first,
      );
      final title = firstUser.text.trim().length > 36
          ? '${firstUser.text.trim().substring(0, 36)}…'
          : (firstUser.text.trim().isNotEmpty
              ? firstUser.text.trim()
              : 'Cortex Session');
      final last = currentMsgs.last;

      await _localDb.putChatRoom(
        LocalChatRoom(
          roomId: archiveId,
          name: title,
          lastMessageText: last.text,
          lastMessageTime: _formatMessageTime(last.createdAt),
          unreadCount: 0,
          isAiCoach: true,
        ),
      );
      for (final m in currentMsgs) {
        await _localDb.putChatMessage(
          LocalChatMessage(
            messageId: '${archiveId}_${m.messageId}',
            roomId: archiveId,
            text: m.text,
            senderId: m.senderId,
            createdAt: m.createdAt,
            type: m.type,
            isPending: false,
            mediaUrl: m.mediaUrl,
            localMediaPath: m.localMediaPath,
            metadataJson: m.metadataJson,
          ),
        );
      }
    }

    await clearHistory('ai_coach');
    _notifyLocalChange(userId);
  }

  @override
  Future<void> resumeCortexSession(String sessionId) async {
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    final archivedMsgs = _localDb.allChatMessages
        .where((m) => m.roomId == sessionId)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (archivedMsgs.isEmpty) return;

    // Archive current active Cortex session before swapping
    await startNewCortexSession();

    // Clear welcome & restore archived messages into active `ai_coach`
    for (final existing in _localDb.allChatMessages
        .where((e) => e.roomId == 'ai_coach')
        .toList()) {
      await _localDb.deleteChatMessage(existing.messageId);
    }
    for (final m in archivedMsgs) {
      await _localDb.putChatMessage(
        LocalChatMessage(
          messageId: m.messageId.replaceFirst('${sessionId}_', ''),
          roomId: 'ai_coach',
          text: m.text,
          senderId: m.senderId,
          createdAt: m.createdAt,
          type: m.type,
          isPending: false,
          mediaUrl: m.mediaUrl,
          localMediaPath: m.localMediaPath,
          metadataJson: m.metadataJson,
        ),
      );
    }

    final last = archivedMsgs.last;
    await _localDb.putChatRoom(
      LocalChatRoom(
        roomId: 'ai_coach',
        name: 'Cortex - AI Guide',
        lastMessageText: last.text,
        lastMessageTime: _formatMessageTime(last.createdAt),
        unreadCount: 0,
        isAiCoach: true,
      ),
    );
    await deleteCortexSession(sessionId);
    _notifyLocalChange(userId);
  }

  @override
  Future<void> deleteCortexSession(String sessionId) async {
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    for (final existing in _localDb.allChatMessages
        .where((e) => e.roomId == sessionId)
        .toList()) {
      await _localDb.deleteChatMessage(existing.messageId);
    }
    await _localDb.deleteChatRoom(sessionId);
    _notifyLocalChange(userId);
  }

  @override
  Future<void> sendScheduledNow(String scheduledId) async {
    final localIdx =
        _localScheduledFallback.indexWhere((m) => m.id == scheduledId);
    if (localIdx != -1) {
      final msg = _localScheduledFallback.removeAt(localIdx);
      await sendMessage(threadId: msg.roomId, text: msg.text);
      return;
    }
    final userId = _resolveUserId();
    if (userId == 'me') return;
    try {
      final row = await _supabase
          .from('scheduled_messages')
          .select()
          .eq('id', scheduledId)
          .eq('sender_id', userId)
          .maybeSingle();
      if (row == null) return;
      final msg = ScheduledMessage.fromJson(row);
      await sendMessage(threadId: msg.roomId, text: msg.text);
      await _supabase
          .from('scheduled_messages')
          .update({'status': 'sent'})
          .eq('id', scheduledId)
          .eq('sender_id', userId);
    } catch (e) {
      debugPrint('[ChatRepository] sendScheduledNow error: $e');
    }
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final networkInfo = ref.watch(networkInfoProvider);
  final localDb = ref.watch(localDatabaseProvider);
  final localStorage = ref.watch(localStorageServiceProvider);
  return SupabaseChatRepository(
    Supabase.instance.client,
    networkInfo,
    localDb,
    localStorage,
  );
});
