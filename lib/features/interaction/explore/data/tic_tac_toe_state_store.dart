import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TicTacToeStateStore {
  static const _stateKey = 'quest_ttt_saved_state_v1';

  Future<Map<String, dynamic>?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_stateKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      throw const FormatException('Saved game state is not a map.');
    } catch (error) {
      debugPrint('[TicTacToeStateStore] Load error: $error');
      return null;
    }
  }

  Future<void> save(Map<String, dynamic> state) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_stateKey, jsonEncode(state));
    } catch (error) {
      debugPrint('[TicTacToeStateStore] Save error: $error');
    }
  }
}
