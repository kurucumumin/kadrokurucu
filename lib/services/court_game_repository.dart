import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/court_game.dart';
import '../models/sport_type.dart';

class CourtGameRepository {
  const CourtGameRepository(this.client);
  final SupabaseClient client;

  Future<List<CourtPlayer>> players(SportType sport, {bool includeUnregistered = false}) async {
    final profiles = <int, Map<String, dynamic>>{};
    for (var offset = 0;; offset += 100) {
      final rows = await client
          .from('player_sports')
          .select('player_id,position_code,rating,additional_positions')
          .eq('sport_code', sport.name)
          .order('player_id')
          .range(offset, offset + 99);
      for (final r in rows) {
        profiles[(r['player_id'] as num).toInt()] = r;
      }
      if (rows.length < 100) break;
    }
    final result = <CourtPlayer>[];
    for (var offset = 0;; offset += 100) {
      final rows = await client.from('players').select('id,name').order('id').range(offset, offset + 99);
      for (final r in rows) {
        final id = (r['id'] as num).toInt();
        final profile = profiles[id];
        if (profile == null && !includeUnregistered) continue;
        result.add(
          CourtPlayer(
            id: id,
            name: r['name'] as String,
            position: profile?['position_code'] as String?,
            rating: (profile?['rating'] as num?)?.toDouble(),
            additionalPositions: (profile?['additional_positions'] as List?)?.whereType<String>().toList() ?? const [],
          ),
        );
      }
      if (rows.length < 100) break;
    }
    result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  Future<void> saveProfile(SportType sport, CourtPlayer player, String position, double? rating, {List<String> additionalPositions = const []}) async {
    if (player.position == null) {
      await client.from('player_sports').insert({'player_id': player.id, 'sport_code': sport.name, 'position_code': position});
    }
    await client
        .from('player_sports')
        .update({'position_code': position, 'rating': rating, 'additional_positions': additionalPositions.where((p) => p != position).toSet().toList()})
        .eq('player_id', player.id)
        .eq('sport_code', sport.name)
        .select('player_id')
        .single();
  }

  Future<void> addPlayer(SportType sport, String name, String position, double? rating, {int? existingId, List<String> additionalPositions = const []}) async {
    await client.rpc('add_court_player_v312', params: {'p_sport': sport.name,
      'p_name': name.trim(), 'p_position': position, 'p_rating': rating, 'p_existing_id': existingId, 'p_extra': additionalPositions.where((p) => p != position).toSet().toList()});
  }

  Future<void> removeProfile(SportType sport, int playerId) async {
    await client.from('player_sports').delete().eq('player_id',playerId).eq('sport_code',sport.name).select('player_id').single();
  }

  Future<List<Map<String, dynamic>>> matches(SportType sport) async =>
      await client.from('court_matches').select().eq('sport_code', sport.name).order('created_at', ascending: false).order('id', ascending: false).limit(50);

  Future<Map<String, dynamic>> match(String id) async => await client.from('court_matches').select().eq('id', id).single();

  Future<String> create(SportType sport, String title, int size, CourtTeams teams, int bestOf) async =>
      (await client.rpc('create_court_match_v312', params: {
        'p_sport': sport.name,
        'p_title': title,
        'p_size': size,
        'p_a': teams.a.map((p) => p.id).toList(),
        'p_b': teams.b.map((p) => p.id).toList(),
        'p_best_of': bestOf,
        'p_positions': {for (final p in [...teams.a, ...teams.b]) p.id.toString(): p.position},
      })) as String;

  Future<void> rename(String id, int revision, String title) async {
    await client.rpc('rename_court_match_v312', params: {'p_id': id, 'p_revision': revision, 'p_title': title});
  }

  Future<void> action(
    String id,
    int revision,
    String action, {
    String? team,
    int? player,
    String? kind,
    int? points,
  }) async {
    await client.rpc('court_action_v2220', params: {
      'p_id': id,
      'p_revision': revision,
      'p_action': action,
      'p_team': team,
      'p_player': player,
      'p_kind': kind,
      'p_points': points,
    });
  }

  Future<void> replacePlayer({
    required String matchId,
    required int revision,
    required String team,
    required int oldPlayerId,
    required int newPlayerId,
    bool swap = false,
  }) async {
    await client.rpc('court_change_roster_v3012', params: {
      'p_id': matchId,
      'p_revision': revision,
      'p_team': team,
      'p_old_player': oldPlayerId,
      'p_new_player': newPlayerId,
      'p_swap': swap,
    });
  }
}
