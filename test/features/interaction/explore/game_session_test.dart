import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/interaction/explore/data/game_session_models.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/game_session_bubble.dart';

Widget _wrap(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        extensions: [AppTheme.darkColors],
      ),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  group('GameSession models & routing', () {
    test('buildRoute resolves Truth or Dare and Tic-Tac-Toe spectator routes', () {
      const tod = GameSession(
        id: 'sess-1',
        roomId: 'room-1',
        gameSlug: 'truth-or-dare',
        mode: GameRoomMode.party,
        maxPlayers: 12,
        status: GameSessionStatus.active,
        hostUserId: 'u1',
        participants: [
          GameSessionParticipant(userId: 'u1', displayName: 'Ama', seat: 'host'),
        ],
      );
      expect(
        tod.buildRoute(currentUserId: 'u1', peerName: 'Crew'),
        contains('/tod/sess-1'),
      );

      const tttFull = GameSession(
        id: 'sess-2',
        roomId: 'room-1',
        gameSlug: 'tictactoe',
        mode: GameRoomMode.duel,
        maxPlayers: 2,
        status: GameSessionStatus.active,
        hostUserId: 'u1',
        participants: [
          GameSessionParticipant(userId: 'u1', displayName: 'Ama', seat: 'X'),
          GameSessionParticipant(userId: 'u2', displayName: 'Kofi', seat: 'O'),
          GameSessionParticipant(
            userId: 'u3',
            displayName: 'Esi',
            role: 'spectator',
          ),
        ],
      );
      expect(tttFull.isFullForPlayers, isTrue);
      expect(
        tttFull.buildRoute(currentUserId: 'u3'),
        contains('spectator=1'),
      );
    });
  });

  group('GameSessionBubble states', () {
    testWidgets('renders Live Call badge, Spectate on full duel, and Rematch when finished', (
      tester,
    ) async {
      const activeFullDuel = GameSession(
        id: 'sess-live',
        roomId: 'room-1',
        gameSlug: 'tictactoe',
        mode: GameRoomMode.duel,
        maxPlayers: 2,
        status: GameSessionStatus.active,
        hostUserId: 'u1',
        activeCallId: 'call-99',
        participants: [
          GameSessionParticipant(userId: 'u1', displayName: 'Ama', seat: 'X'),
          GameSessionParticipant(userId: 'u2', displayName: 'Kofi', seat: 'O'),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          const GameSessionBubble(
            sessionId: 'sess-live',
            sentByMe: false,
            time: '14:20',
            overrideSession: activeFullDuel,
          ),
        ),
      );

      expect(find.text('Tic-Tac-Toe'), findsOneWidget);
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('Spectate'), findsOneWidget);
      expect(find.text('Call'), findsOneWidget);
      expect(find.text('14:20'), findsOneWidget);

      const finishedParty = GameSession(
        id: 'sess-done',
        roomId: 'room-1',
        gameSlug: 'truth-or-dare',
        mode: GameRoomMode.party,
        maxPlayers: 12,
        status: GameSessionStatus.finished,
        hostUserId: 'u1',
        resultSummary: '5 rounds played',
        participants: [
          GameSessionParticipant(userId: 'u1', displayName: 'Ama'),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          const GameSessionBubble(
            sessionId: 'sess-done',
            sentByMe: true,
            time: '14:35',
            overrideSession: finishedParty,
          ),
        ),
      );

      expect(find.text('Truth or Dare'), findsOneWidget);
      expect(find.text('5 rounds played'), findsOneWidget);
      expect(find.text('Rematch'), findsOneWidget);
    });
  });
}
