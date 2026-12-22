bool isValidRemoteTicTacToeMove({
  required int index,
  required String mark,
  required int? round,
  required int currentRound,
  required String localMark,
  required bool isXTurn,
}) {
  if (index < 0 ||
      index >= 9 ||
      (mark != 'X' && mark != 'O') ||
      round != currentRound ||
      mark == localMark) {
    return false;
  }
  return mark == (isXTurn ? 'X' : 'O');
}
