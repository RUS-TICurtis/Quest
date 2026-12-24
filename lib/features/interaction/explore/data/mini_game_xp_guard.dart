import 'package:shared_preferences/shared_preferences.dart';

/// Enforces a daily XP cap across mini-games to prevent infinite solo XP farming.
class MiniGameXpGuard {
  static const int dailyCap = 100;

  static String _todayKey() {
    final now = DateTime.now();
    return 'mini_game_xp_${now.year}_${now.month}_${now.day}';
  }

  /// Returns the actual XP granted (clamped to remaining daily allowance).
  static Future<int> claimXp(int requested) async {
    if (requested <= 0) return 0;
    final prefs = await SharedPreferences.getInstance();
    final key = _todayKey();
    final earnedToday = prefs.getInt(key) ?? 0;
    final remaining = (dailyCap - earnedToday).clamp(0, dailyCap);
    final granted = requested.clamp(0, remaining);
    if (granted > 0) {
      await prefs.setInt(key, earnedToday + granted);
    }
    return granted;
  }
}
