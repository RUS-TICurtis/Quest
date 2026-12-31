import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/explore/data/game_session_models.dart';
import 'package:quest/features/interaction/explore/data/game_session_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final gameSessionRepositoryProvider = Provider<GameSessionRepository>((ref) {
  return GameSessionRepository(Supabase.instance.client);
});

final gameSessionProvider =
    StreamProvider.autoDispose.family<GameSession?, String>((ref, sessionId) {
  return ref.watch(gameSessionRepositoryProvider).watchSession(sessionId);
});
