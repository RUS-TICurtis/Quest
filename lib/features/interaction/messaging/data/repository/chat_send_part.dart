part of '../chat_repository.dart';

mixin _ChatSendPart on _ChatRepoBase {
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
      isPending: userId != 'me' &&
          threadId != 'ai_coach' &&
          threadId != 'pocket' &&
          threadId != 'saved_messages',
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

    // 2.5 Handle My Pocket (self-chat) & Cortex AI Coach response
    if (threadId == 'pocket' || threadId == 'saved_messages') {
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
      final typeStr = type.toString().split('.').last;
      final needsMediaUpload =
          (type == MessageType.image || type == MessageType.video) &&
          (mediaUrl == null || mediaUrl.isEmpty) &&
          localMediaPath != null &&
          localMediaPath.isNotEmpty;

      // Notify UI immediately so optimistic bubble renders before upload.
      if (needsMediaUpload) {
        _notifyLocalChange(userId);
      }

      try {
        String? resolvedMediaUrl = mediaUrl;
        if (needsMediaUpload) {
          final isOnline = await _networkInfo.isConnected;
          if (!isOnline) {
            // Stay pending in Drift outbox; flushPending uploads on reconnect.
            return;
          }
          resolvedMediaUrl = await _uploadLocalChatMedia(
            localPath: localMediaPath,
            typeStr: typeStr,
          );
          if (_cancelledUploadIds.remove(tempId)) {
            return;
          }
          if (resolvedMediaUrl == null || resolvedMediaUrl.isEmpty) {
            throw Exception('Media upload failed');
          }
        }

        if (_cancelledUploadIds.remove(tempId)) {
          return;
        }

        final serverId = await _sendPayloadToRemote(
          roomId: threadId,
          senderId: userId,
          text: text,
          timeIso: now.toIso8601String(),
          typeStr: typeStr,
          clientId: tempId,
          mediaUrl: resolvedMediaUrl,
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
          type: typeStr,
          isPending: false,
          mediaUrl: resolvedMediaUrl,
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
        _notifyLocalChange(userId);
      } catch (e) {
        debugPrint('[ChatRepository] online send failed: $e');
        if (_cancelledUploadIds.remove(tempId)) return;
        await _localDb.putChatMessage(
          LocalChatMessage(
            messageId: tempId,
            clientId: tempId,
            roomId: threadId,
            text: text,
            senderId: userId,
            createdAt: now.toIso8601String(),
            type: typeStr,
            isPending: false,
            isFailed: true,
            mediaUrl: mediaUrl,
            localMediaPath: localMediaPath,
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
}
