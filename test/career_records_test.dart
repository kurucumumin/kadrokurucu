import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/models/match_record.dart';
import 'package:kadro_kurucu_app/models/player.dart';
import 'package:kadro_kurucu_app/models/position.dart';
import 'package:kadro_kurucu_app/widgets/player_career_panel.dart';

void main() {
  const player = Player(id: 1, name: 'P', position: Position.striker, rating: 3);
  MatchRecord match(int day, int a, int b, int goals, {bool completed = true, bool present = true}) => MatchRecord(
    id: '$day', playedAt: DateTime(2026, 12, day), title: 'M', teamSizeLabel: '8v8', formationId: 'f', formationName: 'f',
    teamASlots: present ? {'s': player} : {}, teamBSlots: {}, scoreA: a, scoreB: b,
    goalsByPlayerId: {1: goals}, balancePercent: 100, teamAColorValue: 0, teamBColorValue: 0, isCompleted: completed,
  );
  test('Empty career', () {
    final result = CareerRecords.fromMatches(1, []);
    expect(result.goals, 0); expect(result.winStreak, 0);
  });
  test('Chronological streak, draws reset, incomplete and absent excluded', () {
    final result = CareerRecords.fromMatches(1, [match(5, 4, 1, 4), match(2, 2, 1, 2), match(1, 3, 1, 3), match(3, 2, 2, 1), match(4, 9, 0, 9, completed: false), match(6, 10, 0, 10, present: false)]);
    expect(result.goals, 4); expect(result.contributions, 4); expect(result.winStreak, 2);
  });
}
