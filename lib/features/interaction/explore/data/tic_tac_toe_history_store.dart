import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TicTacToeHistoryStore {
  static const _historyKey = 'quest_ttt_history_v1';

  final List<Map<String, dynamic>> entries = [];

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_historyKey) ?? const [];
      final parsed = raw
          .map((entry) {
            try {
              return jsonDecode(entry) as Map<String, dynamic>;
            } catch (error) {
              debugPrint(
                '[TicTacToeHistoryStore] Invalid history entry: $error',
              );
              return null;
            }
          })
          .whereType<Map<String, dynamic>>()
          .toList();
      entries
        ..clear()
        ..addAll(parsed);
    } catch (error) {
      debugPrint('[TicTacToeHistoryStore] Load error: $error');
    }
  }

  Future<void> add({
    required String winner,
    required String localMark,
    required String opponent,
  }) async {
    final outcome = winner == 'Draw'
        ? 'Draw'
        : (winner == localMark ? 'Won as $localMark' : 'Lost as $localMark');
    entries.insert(0, {
      'outcome': outcome,
      'opponent': opponent,
      'playedAt': DateTime.now().toIso8601String(),
    });
    if (entries.length > 25) entries.removeRange(25, entries.length);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyKey, entries.map(jsonEncode).toList());
    } catch (error) {
      debugPrint('[TicTacToeHistoryStore] Save error: $error');
    }
  }
}
