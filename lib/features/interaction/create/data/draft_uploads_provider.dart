import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/media/media_purpose.dart';
import 'package:quest/core/media/media_service_gateway.dart';
import 'package:quest/features/identity/profile/data/creator_videos_provider.dart';
import 'package:quest/features/interaction/create/data/models/draft_upload_item.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Persisted offline drafts and pending/failed uploads manager.
/// Backs both Profile → Uploads and Manage Videos.
class DraftUploadsNotifier extends Notifier<List<DraftUploadItem>> {
  static const String _storageKey = 'quest_draft_uploads_v1';
  final Set<String> _activePublishIds = {};

  @override
  List<DraftUploadItem> build() {
    _hydrate();
    return const [];
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      var recoveredAny = false;
      final items = decoded
          .whereType<Map>()
          .map((m) {
            final item = DraftUploadItem.fromJson(Map<String, dynamic>.from(m));
            if (item.status == DraftUploadStatus.pending) {
              recoveredAny = true;
              return item.copyWith(
                status: DraftUploadStatus.failed,
                errorMessage: 'Upload interrupted. Tap to retry.',
              );
            }
            return item;
          })
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      state = items;
      if (recoveredAny) {
        await _persist(items);
      }
    } catch (e) {
      debugPrint('[DraftUploadsNotifier] Hydrate error: $e');
    }
  }

  Future<void> _persist(List<DraftUploadItem> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
      await prefs.setString(_storageKey, encoded);
    } catch (e) {
      debugPrint('[DraftUploadsNotifier] Persist error: $e');
    }
  }

  Future<void> saveDraft(DraftUploadItem item) async {
    final next = [
      item,
      ...state.where((existing) => existing.id != item.id),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    state = next;
    await _persist(next);
  }

  Future<void> removeDraft(String id) async {
    final next = state.where((e) => e.id != id).toList();
    state = next;
    await _persist(next);
  }

  Future<void> updateStatus(
    String id,
    DraftUploadStatus status, {
    String? errorMessage,
  }) async {
    final next = state.map((item) {
      if (item.id != id) return item;
      return item.copyWith(
        status: status,
        errorMessage: errorMessage,
        clearError: status != DraftUploadStatus.failed,
      );
    }).toList();
    state = next;
    await _persist(next);
  }

  /// Attempts to upload and publish a single draft/pending item.
  /// Returns `true` when published and removed from the draft queue.
  Future<bool> publishDraft(String id) async {
    if (_activePublishIds.contains(id)) return false;
    final idx = state.indexWhere((e) => e.id == id);
    if (idx == -1) return false;
    final item = state[idx];

    _activePublishIds.add(id);
    await updateStatus(id, DraftUploadStatus.pending);

    String? finalMedia;
    String? finalMuxPlaybackId;

    try {
      final localPath = item.effectiveMediaPath;
      if (!item.isText && localPath != null && localPath.isNotEmpty) {
        if (localPath.startsWith('http')) {
          finalMedia = localPath;
        } else {
          final file = File(localPath);
          if (!await file.exists()) {
            await updateStatus(
              id,
              DraftUploadStatus.failed,
              errorMessage: 'Media file is no longer on this device.',
            );
            return false;
          }
          if (item.isVideo) {
            final result = await MediaServiceGateway.uploadVideo(
              file,
              MediaPurpose.feed,
            );
            if (result == null) {
              await updateStatus(
                id,
                DraftUploadStatus.failed,
                errorMessage: 'Couldn\'t upload video. Tap to retry.',
              );
              return false;
            }
            if (result.usedFallback) {
              finalMedia = result.url;
            } else {
              finalMuxPlaybackId = result.url;
            }
          } else {
            final url = await MediaServiceGateway.uploadImage(
              file,
              MediaPurpose.feed,
            );
            if (url == null || !url.startsWith('http')) {
              await updateStatus(
                id,
                DraftUploadStatus.failed,
                errorMessage: 'Couldn\'t upload photo. Tap to retry.',
              );
              return false;
            }
            finalMedia = url;
          }
        }
      }

      final res = await Supabase.instance.client.functions.invoke(
        'publish-experience',
        body: {
          'media_url': finalMedia,
          'mux_playback_id': finalMuxPlaybackId,
          'mux_asset_id': null,
          'caption':
              item.description.isNotEmpty ? item.description : item.title,
          'is_muted': item.isMuted,
          'trim_start_ms': item.trimStartMs,
          'trim_end_ms': item.trimEndMs,
          'destinations':
              item.destinations.isNotEmpty ? item.destinations : const ['feed'],
          'community_id': item.communityId,
          'quest_id': item.questId,
          'tagged_users': item.taggedUsers,
        },
      );

      final data = res.data;
      final success =
          res.status < 400 && data is Map && data['success'] == true;
      if (success) {
        await removeDraft(id);
        await ref.read(creatorVideosProvider.notifier).refresh();
        return true;
      }

      await updateStatus(
        id,
        DraftUploadStatus.failed,
        errorMessage: 'Couldn\'t publish right now. Tap to retry.',
      );
      return false;
    } catch (e) {
      debugPrint('[DraftUploadsNotifier] publishDraft error: $e');
      await updateStatus(
        id,
        DraftUploadStatus.failed,
        errorMessage: 'Waiting for connection. Tap to retry.',
      );
      return false;
    } finally {
      _activePublishIds.remove(id);
    }
  }

  /// Retries all pending and failed offline uploads sequentially.
  Future<int> publishAllPending() async {
    final ids = state
        .where((e) =>
            e.status == DraftUploadStatus.pending ||
            e.status == DraftUploadStatus.failed)
        .map((e) => e.id)
        .toList();
    int published = 0;
    for (final id in ids) {
      if (await publishDraft(id)) published++;
    }
    return published;
  }
}

final draftUploadsProvider =
    NotifierProvider<DraftUploadsNotifier, List<DraftUploadItem>>(
  DraftUploadsNotifier.new,
);
