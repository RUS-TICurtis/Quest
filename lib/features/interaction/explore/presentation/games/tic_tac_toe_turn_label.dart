String ticTacToeTurnLabel({
  required String? winner,
  required bool isOnline,
  required bool vsAi,
  required String localMark,
  required bool isXTurn,
}) {
  if (winner == 'Draw') return 'Draw';
  if (winner != null) {
    if (isOnline || vsAi) {
      return winner == localMark
          ? 'You win'
          : isOnline
          ? 'Friend wins'
          : 'Computer wins';
    }
    return '$winner wins';
  }

  final isLocalTurn = (localMark == 'X') == isXTurn;
  if (isOnline) return isLocalTurn ? 'Your turn' : "Opponent's turn";
  if (vsAi) return isLocalTurn ? 'Your turn' : 'Computer is thinking…';
  return isXTurn ? "X's turn" : "O's turn";
}
