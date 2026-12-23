import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/sport_type.dart';

class SportPositionOption {
  const SportPositionOption(this.code, this.label);
  final String code, label;
}

class SportCatalog {
  const SportCatalog(this.positions, this.formats, {this.position, this.rating, this.jerseyNumber});
  final List<SportPositionOption> positions;
  final List<int> formats;
  final String? position;
  final double? rating;
  final int? jerseyNumber;
}

class SportCatalogRepository {
  const SportCatalogRepository(this.client);
  final SupabaseClient client;

  Future<SportCatalog> load(SportType sport, int? playerId) async {
    final positions = await client.from('sport_positions').select('code,label').eq('sport_code', sport.name).order('sort_order');
    final formats = await client.from('sport_formats').select('players_per_team').eq('sport_code', sport.name).order('players_per_team');
    if (positions.isEmpty || formats.isEmpty) throw StateError('Spor kataloğu eksik.');
    final profile = playerId == null ? null : await client.from('player_sports').select('position_code,rating,jersey_number').eq('sport_code', sport.name).eq('player_id', playerId).maybeSingle();
    return SportCatalog(
      positions.map((r) => SportPositionOption(r['code'] as String, r['label'] as String)).toList(),
      formats.map((r) => (r['players_per_team'] as num).toInt()).toList(),
      position: profile?['position_code'] as String?, rating: (profile?['rating'] as num?)?.toDouble(), jerseyNumber: (profile?['jersey_number'] as num?)?.toInt(),
    );
  }

  Future<void> saveJersey(SportType sport,int playerId,int? number) async {
    if(sport==SportType.football)throw StateError('Bağlı oyuncu gerekli.');
    await client.from('player_sports').update({'jersey_number':number}).eq('player_id',playerId).eq('sport_code',sport.name).select('player_id').single();
  }

  Future<void> savePosition(SportType sport, int playerId, String code, {required bool exists}) async {
    if (sport == SportType.football) throw StateError('Bağlı oyuncu hesabı gerekli.');
    if (exists) {
      await client.from('player_sports').update({'position_code': code}).eq('player_id', playerId).eq('sport_code', sport.name).select('position_code').single();
    } else {
      await client.from('player_sports').insert({'player_id': playerId, 'sport_code': sport.name, 'position_code': code});
    }
  }
}
