import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_rules.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_turn_label.dart';

void main() {
  group('isValidRemoteTicTacToeMove', () {
    test('accepts the opponent mark for the current turn and round', () {
      expect(
        isValidRemoteTicTacToeMove(
          index: 4,
          mark: '?',
          round: 2,
          currentRound: 2,
          localMark: 'O',
          isXTurn: true,
        ),
        isFalse,
      );
      expect(
        isValidRemoteTicTacToeMove(
          index: 4,
          mark: 'X',
          round: 2,
          currentRound: 2,
          localMark: 'O',
          isXTurn: true,
        ),
        isTrue,
      );
    });

    test('rejects invalid marks, out-of-turn moves, and stale rounds', () {
      expect(
        isValidRemoteTicTacToeMove(
          index: 4,
          mark: 'O',
          round: 2,
          currentRound: 2,
          localMark: 'O',
          isXTurn: true,
        ),
        isFalse,
      );
      expect(
        isValidRemoteTicTacToeMove(
          index: 4,
          mark: 'X',
          round: 1,
          currentRound: 2,
          localMark: 'O',
          isXTurn: true,
        ),
        isFalse,
      );
      expect(
        isValidRemoteTicTacToeMove(
          index: 9,
          mark: 'X',
          round: 2,
          currentRound: 2,
          localMark: 'O',
          isXTurn: true,
        ),
        isFalse,
      );
    });
  });

  group('ticTacToeTurnLabel', () {
    test('shows the local turn for an online O player', () {
      expect(
        ticTacToeTurnLabel(
          winner: null,
          isOnline: true,
          vsAi: false,
          localMark: 'O',
          isXTurn: false,
        ),
        'Your turn',
      );
    });

    test('shows a peer turn when the other mark is due', () {
      expect(
        ticTacToeTurnLabel(
          winner: null,
          isOnline: true,
          vsAi: false,
          localMark: 'O',
          isXTurn: true,
        ),
        "Opponent's turn",
      );
    });

    test('shows the computer while it opens for a local O player', () {
      expect(
        ticTacToeTurnLabel(
          winner: null,
          isOnline: false,
          vsAi: true,
          localMark: 'O',
          isXTurn: true,
        ),
        'Computer is thinking…',
      );
    });
  });
}
