import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/models/formation.dart';
import 'package:kadro_kurucu_app/models/player.dart';
import 'package:kadro_kurucu_app/models/position.dart';
import 'package:kadro_kurucu_app/models/team_size.dart';
import 'package:kadro_kurucu_app/services/team_generator.dart';

void main() {
  final formation = defaultFormationFor(TeamSize.eight);
  final positions = {TacticalRole.goalkeeper: Position.goalkeeper,
    TacticalRole.defender: Position.centerBack,
    TacticalRole.midfielder: Position.midfield,
    TacticalRole.forward: Position.striker};
  final players = <Player>[];
  for (final slot in formation.slots) {
    for (var i = 0; i < 2; i++) {
      final id = players.length + 1;
      players.add(Player(id: id, name: 'P$id', position: positions[slot.role]!, rating: 3.5));
    }
  }
  final keepers = players.where((p) => p.position == Position.goalkeeper).toList();
  test('Sabit kaleciler alternatiflerde korunur, oyuncu tekrarlanmaz', () {
    for (var seed = 0; seed < 8; seed++) {
      final result = TeamGenerator().generateTeams(players, formation: formation,
        variationSeed: seed, lockedTeams: {keepers.first.id: TeamSide.a, keepers.last.id: TeamSide.b});
      expect(result.teamA.map((p) => p.id), contains(keepers.first.id));
      expect(result.teamB.map((p) => p.id), contains(keepers.last.id));
      expect([...result.teamA, ...result.teamB].map((p) => p.id).toSet().length, players.length);
    }
  });
  test('Ayni takima iki kaleci sabitlemek reddedilir', () {
    expect(() => TeamGenerator().generateTeams(players, formation: formation,
      lockedTeams: {keepers.first.id: TeamSide.a, keepers.last.id: TeamSide.a}), throwsException);
  });
}
