part of '../user_provider.dart';

extension UserNotifierSocialPart on UserNotifier {
  Future<void> toggleJoinCommunity(String communityId) async {
    final currentState = _currentUserState;
    final userId = _currentAuthUserId;
    if (currentState == null) return;

    final list = List<String>.from(currentState.joinedCommunityIds);
    final isJoining = !list.contains(communityId);

    if (isJoining) {
      list.add(communityId);
      _emitUserState(currentState.copyWith(joinedCommunityIds: list));
      if (userId != null && userId.isNotEmpty) {
        try {
          await _repository.joinCommunity(userId, communityId);
          final awarded = await _repository.awardXp(communityId, 'community_join');
          if (awarded > 0) await applyServerAwardLocally(awarded);
        } catch (e) {
          list.remove(communityId);
          _emitUserState(currentState.copyWith(joinedCommunityIds: list));
          rethrow;
        }
      }
    } else {
      list.remove(communityId);
      _emitUserState(currentState.copyWith(joinedCommunityIds: list));
      if (userId != null && userId.isNotEmpty) {
        try {
          await _repository.leaveCommunity(userId, communityId);
        } catch (e) {
          list.add(communityId);
          _emitUserState(currentState.copyWith(joinedCommunityIds: list));
          rethrow;
        }
      }
    }
  }

  Future<void> toggleRsvpEvent(String eventId) async {
    final currentState = _currentUserState;
    final userId = _currentAuthUserId;
    if (currentState == null) return;

    final list = List<String>.from(currentState.rsvpdEventIds);
    final isRsvping = !list.contains(eventId);

    if (isRsvping) {
      list.add(eventId);
      _emitUserState(currentState.copyWith(rsvpdEventIds: list));
      if (userId != null && userId.isNotEmpty) {
        try {
          await _repository.rsvpEvent(userId, eventId);
          final awarded = await _repository.awardXp(eventId, 'event_rsvp');
          if (awarded > 0) await applyServerAwardLocally(awarded);
        } catch (e) {
          list.remove(eventId);
          _emitUserState(currentState.copyWith(rsvpdEventIds: list));
          rethrow;
        }
      }
    } else {
      list.remove(eventId);
      _emitUserState(currentState.copyWith(rsvpdEventIds: list));
      if (userId != null && userId.isNotEmpty) {
        try {
          await _repository.cancelRsvpEvent(userId, eventId);
        } catch (e) {
          list.add(eventId);
          _emitUserState(currentState.copyWith(rsvpdEventIds: list));
          rethrow;
        }
      }
    }
  }
}
