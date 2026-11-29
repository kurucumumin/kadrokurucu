import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/match_record.dart';
import '../models/player.dart';

class StorageService {
  static const _playersKey = 'kadrokurucu_players_v2';
  static const _matchesKey = 'kadrokurucu_matches_v2';
  static const _darkModeKey = 'kadrokurucu_dark_mode_v1';
  static const _lastSelectedPlayerKey = 'kadrokurucu_last_selected_player_v1';
  static const _ugcTermsAcceptedKey = 'kadrokurucu_ugc_terms_v1';

  final SharedPreferences preferences;

  StorageService(this.preferences);

  List<Player> loadPlayers() {
    final raw = preferences.getString(_playersKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => Player.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> savePlayers(List<Player> players) => preferences.setString(
        _playersKey,
        jsonEncode(players.map((player) => player.toJson()).toList()),
      );

  List<MatchRecord> loadMatches() {
    final raw = preferences.getString(_matchesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => MatchRecord.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveMatches(List<MatchRecord> matches) => preferences.setString(
        _matchesKey,
        jsonEncode(matches.map((match) => match.toJson()).toList()),
      );

  bool loadDarkMode() => preferences.getBool(_darkModeKey) ?? false;

  Future<void> saveDarkMode(bool enabled) =>
      preferences.setBool(_darkModeKey, enabled);

  int? loadLastSelectedPlayerId() => preferences.getInt(_lastSelectedPlayerKey);

  Future<void> saveLastSelectedPlayerId(int playerId) =>
      preferences.setInt(_lastSelectedPlayerKey, playerId);

  Future<void> clearLastSelectedPlayerId() =>
      preferences.remove(_lastSelectedPlayerKey);

  bool loadUgcTermsAccepted() => preferences.getBool(_ugcTermsAcceptedKey) ?? false;

  Future<void> saveUgcTermsAccepted(bool accepted) =>
      preferences.setBool(_ugcTermsAcceptedKey, accepted);

  Future<void> clearPrivateSessionState() async {
    await preferences.remove(_lastSelectedPlayerKey);
  }
}
