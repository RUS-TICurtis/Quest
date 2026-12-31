import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum GameRoomMode { duel, party }

enum GameSessionStatus { waiting, active, finished, expired }

class GameCatalogEntry {
  final String slug;
  final String title;
  final String subtitle;
  final GameRoomMode mode;
  final int maxPlayers;
  final IconData icon;
  final bool liveMultiplayerReady;

  const GameCatalogEntry({
    required this.slug,
    required this.title,
    required this.subtitle,
    required this.mode,
    required this.maxPlayers,
    required this.icon,
    this.liveMultiplayerReady = false,
  });

  static const List<GameCatalogEntry> all = [
    GameCatalogEntry(
      slug: 'truth-or-dare',
      title: 'Truth or Dare',
      subtitle: 'Party cards & live call',
      mode: GameRoomMode.party,
      maxPlayers: 12,
      icon: LucideIcons.flame,
      liveMultiplayerReady: true,
    ),
    GameCatalogEntry(
      slug: 'tictactoe',
      title: 'Tic-Tac-Toe',
      subtitle: '2P duel + group spectators',
      mode: GameRoomMode.duel,
      maxPlayers: 2,
      icon: LucideIcons.grid3x3,
      liveMultiplayerReady: true,
    ),
    GameCatalogEntry(
      slug: 'connect-four',
      title: 'Connect 4',
      subtitle: 'Drop four in a row',
      mode: GameRoomMode.duel,
      maxPlayers: 2,
      icon: LucideIcons.circleDot,
      liveMultiplayerReady: true,
    ),
    GameCatalogEntry(
      slug: 'rps',
      title: 'Rock Paper Scissors',
      subtitle: 'Best-of-5 duel',
      mode: GameRoomMode.duel,
      maxPlayers: 2,
      icon: LucideIcons.hand,
      liveMultiplayerReady: true,
    ),
    GameCatalogEntry(
      slug: 'word-duel',
      title: 'Word Duel',
      subtitle: '5-letter word race',
      mode: GameRoomMode.duel,
      maxPlayers: 2,
      icon: LucideIcons.type,
      liveMultiplayerReady: true,
    ),
    GameCatalogEntry(
      slug: 'quick-draw',
      title: 'Quick Draw',
      subtitle: 'Live sketch & guess',
      mode: GameRoomMode.party,
      maxPlayers: 12,
      icon: LucideIcons.paintbrush,
      liveMultiplayerReady: true,
    ),
    GameCatalogEntry(
      slug: 'would-you-rather',
      title: 'Would You Rather',
      subtitle: 'Group dilemma vote',
      mode: GameRoomMode.party,
      maxPlayers: 12,
      icon: LucideIcons.scale,
      liveMultiplayerReady: true,
    ),
    GameCatalogEntry(
      slug: 'mini-crossword',
      title: 'Mini Crossword',
      subtitle: 'Co-op 5×5 puzzle',
      mode: GameRoomMode.party,
      maxPlayers: 12,
      icon: LucideIcons.grid2x2,
      liveMultiplayerReady: true,
    ),
  ];

  static GameCatalogEntry bySlug(String slug) {
    return all.firstWhere(
      (g) => g.slug == slug,
      orElse: () => all.first,
    );
  }
}

class GameSessionParticipant {
  final String userId;
  final String displayName;
  final String? avatarUrl;
  final String role; // 'player' | 'spectator'
  final String? seat;
  final bool inCall;
  final bool mutedNotifications;

  const GameSessionParticipant({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    this.role = 'player',
    this.seat,
    this.inCall = false,
    this.mutedNotifications = false,
  });

  bool get isPlayer => role == 'player';
  bool get isSpectator => role == 'spectator';

  factory GameSessionParticipant.fromRow(Map<String, dynamic> row) {
    final profile = row['profiles'] is Map
        ? Map<String, dynamic>.from(row['profiles'] as Map)
        : const <String, dynamic>{};
    final name = (profile['name'] ?? profile['username'] ?? 'Player')
        .toString()
        .trim();
    return GameSessionParticipant(
      userId: row['user_id']?.toString() ?? '',
      displayName: name.isEmpty ? 'Player' : name,
      avatarUrl: profile['avatar_url']?.toString(),
      role: row['role']?.toString() ?? 'player',
      seat: row['seat']?.toString(),
      inCall: row['in_call'] == true,
      mutedNotifications: row['muted_notifications'] == true,
    );
  }
}

class GameSession {
  final String id;
  final String roomId;
  final String gameSlug;
  final GameRoomMode mode;
  final int maxPlayers;
  final GameSessionStatus status;
  final String hostUserId;
  final String? activeCallId;
  final String? resultSummary;
  final DateTime? expiresAt;
  final List<GameSessionParticipant> participants;

  const GameSession({
    required this.id,
    required this.roomId,
    required this.gameSlug,
    required this.mode,
    required this.maxPlayers,
    required this.status,
    required this.hostUserId,
    this.activeCallId,
    this.resultSummary,
    this.expiresAt,
    this.participants = const [],
  });

  GameCatalogEntry get catalog => GameCatalogEntry.bySlug(gameSlug);
  bool get hasActiveCall => activeCallId != null && activeCallId!.isNotEmpty;
  List<GameSessionParticipant> get players =>
      participants.where((p) => p.isPlayer).toList();
  bool get isFullForPlayers => players.length >= maxPlayers;

  GameSessionParticipant? participantFor(String? userId) {
    if (userId == null || userId.isEmpty) return null;
    for (final p in participants) {
      if (p.userId == userId) return p;
    }
    return null;
  }

  /// Resolves the target route for entering this session based on game slug
  /// and assigned seat/role.
  String buildRoute({String? currentUserId, String? peerName}) {
    final me = participantFor(currentUserId);
    final roleMark = me?.seat == 'X' ? 'X' : 'O';
    final params = <String, String>{
      'session': id,
      if (gameSlug == 'tictactoe') 'role': roleMark,
      if (me?.isSpectator == true) 'spectator': '1',
      if (peerName != null && peerName.trim().isNotEmpty)
        'peer': peerName.trim(),
    };
    if (gameSlug == 'truth-or-dare') {
      return Uri(path: '/tod/$id', queryParameters: params).toString();
    }
    return Uri(
      path: '/explore/games/$gameSlug',
      queryParameters: params,
    ).toString();
  }

  factory GameSession.fromRow(
    Map<String, dynamic> row, {
    List<GameSessionParticipant> participants = const [],
  }) {
    final rawStatus = row['status']?.toString() ?? 'waiting';
    final status = switch (rawStatus) {
      'active' => GameSessionStatus.active,
      'finished' => GameSessionStatus.finished,
      'expired' => GameSessionStatus.expired,
      _ => GameSessionStatus.waiting,
    };
    final mode = row['mode']?.toString() == 'party'
        ? GameRoomMode.party
        : GameRoomMode.duel;
    return GameSession(
      id: row['id']?.toString() ?? '',
      roomId: row['room_id']?.toString() ?? '',
      gameSlug: row['game_slug']?.toString() ?? 'tictactoe',
      mode: mode,
      maxPlayers: (row['max_players'] as num?)?.toInt() ?? 2,
      status: status,
      hostUserId: row['host_user_id']?.toString() ?? '',
      activeCallId: row['active_call_id']?.toString(),
      resultSummary: row['result_summary']?.toString(),
      expiresAt:
          DateTime.tryParse(row['expires_at']?.toString() ?? '')?.toLocal(),
      participants: participants,
    );
  }
}
