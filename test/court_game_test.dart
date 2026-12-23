import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/models/court_game.dart';
import 'package:kadro_kurucu_app/models/sport_type.dart';

void main() {
  test('equal teams, no duplicate, balanced strength', () {
    final players = List.generate(
      10,
      (i) => CourtPlayer(id: i + 1, name: 'P$i', position: 'p${i % 5}', rating: (i % 5 + 1).toDouble()),
    );
    final t = balanceCourtTeams(players, 5, sport: SportType.basketball);
    expect(t.a.length, 5);
    expect(t.b.length, 5);
    expect([...t.a, ...t.b].map((p) => p.id).toSet().length, 10);
    expect(t.strengthA, t.strengthB);
  });

  test('unrated players are neutral and duplicates rejected', () {
    const p = CourtPlayer(id: 1, name: 'P');
    expect(p.strength, 3);
    expect(() => balanceCourtTeams([p, p, p, p], 2, sport: SportType.basketball), throwsArgumentError);
  });

  test('six a side volleyball requires setters on both teams', () {
    final players = [
      const CourtPlayer(id: 1, name: 'Set1', position: 'setter', rating: 4),
      const CourtPlayer(id: 2, name: 'Set2', position: 'setter', rating: 4),
      for (var i = 0; i < 10; i++) CourtPlayer(id: i + 3, name: 'P$i', position: i.isEven ? 'outside' : 'middle', rating: 3),
    ];
    final t = balanceCourtTeams(players, 6, sport: SportType.volleyball);
    expect(t.a.length, 6);
    expect(t.b.length, 6);
    expect(t.a.where((p) => p.position == 'setter').length, greaterThanOrEqualTo(1));
    expect(t.b.where((p) => p.position == 'setter').length, greaterThanOrEqualTo(1));
  });

  test('volleyball throws when fewer than two setters are selected', () {
    final players = [
      const CourtPlayer(id: 1, name: 'Set1', position: 'setter', rating: 4),
      for (var i = 0; i < 7; i++) CourtPlayer(id: i + 2, name: 'P$i', position: i.isEven ? 'outside' : 'middle', rating: 3),
    ];
    expect(() => balanceCourtTeams(players, 4, sport: SportType.volleyball), throwsArgumentError);
  });

  const setterA = CourtPlayer(id: 1, name: 'Pasör A', position: 'setter', rating: 4);
  const setterB = CourtPlayer(id: 2, name: 'Pasör B', position: 'setter', rating: 3);
  const outsideA = CourtPlayer(id: 3, name: 'Smaçör A', position: 'outside', rating: 5);
  const outsideB = CourtPlayer(id: 4, name: 'Smaçör B', position: 'outside', rating: 2);
  const reserve = CourtPlayer(id: 5, name: 'Yedek', position: 'middle', rating: 3);
  const teams = CourtTeams([setterA, outsideA], [setterB, outsideB]);
  test('opposite team swap preserves roster size and recalculates strength', () {
    final next = changeCourtPlayer(teams, 'A', 3, outsideB, sport: SportType.volleyball, swap: true);
    expect(next.a.map((p) => p.id), [1, 4]);
    expect(next.b.map((p) => p.id), [2, 3]);
    expect(next.strengthA, 6);
    expect(next.strengthB, 8);
    expect(teams.a.map((p) => p.id), [1, 3]);
  });
  test('setter swaps allowed only if both teams retain a setter', () {
    expect(() => changeCourtPlayer(teams, 'A', 1, outsideB, sport: SportType.volleyball, swap: true), throwsArgumentError);
    final next = changeCourtPlayer(teams, 'A', 1, setterB, sport: SportType.volleyball, swap: true);
    expect(next.a.first.id, 2);
    expect(next.b.first.id, 1);
  });
  test('reserve changes keep other team and reject duplicate players', () {
    final next = changeCourtPlayer(teams, 'A', 3, reserve, sport: SportType.volleyball, swap: false);
    expect(next.a.map((p) => p.id), [1, 5]);
    expect(next.b, teams.b);
    expect(() => changeCourtPlayer(teams, 'A', 3, outsideB, sport: SportType.volleyball, swap: false), throwsArgumentError);
    expect(() => changeCourtPlayer(teams, 'A', 1, reserve, sport: SportType.volleyball, swap: false), throwsArgumentError);
  });
  test('volleyball layout reserves front centre for setter and keeps all players', () {
    const libero = CourtPlayer(id: 6, name: 'Libero', position: 'libero');
    const opposite = CourtPlayer(id: 7, name: 'Çapraz', position: 'opposite');
    for (final roster in [
      [outsideA, setterA],
      [libero, outsideA, setterA, opposite],
      [libero, outsideA, reserve, opposite, setterA, outsideB],
    ]) {
      final ordered = volleyballCourtOrder(roster);
      expect(ordered.first, setterA);
      expect(ordered.map((p) => p.id).toSet(), roster.map((p) => p.id).toSet());
      if (roster.length > 2) expect(ordered[3], libero);
    }
  });
  test('volleyball minimizes rating gap among setter-valid partitions', () {
    const ratings = [3.0, 0.5, 3.0, 2.0, 2.0, 1.0, 3.0, 4.5];
    const positions = ['setter', 'libero', 'libero', 'outside', 'outside', 'outside', 'outside', 'setter'];
    final players = List.generate(8, (i) => CourtPlayer(id: i+1, name: 'P$i', position: positions[i], rating: ratings[i]));
    final result = balanceCourtTeams(players, 4, sport: SportType.volleyball);
    var best = double.infinity;
    for (var mask = 0; mask < 256; mask++) {
      final a = [for (var i=0; i<8; i++) if ((mask & (1<<i)) != 0) players[i]];
      final b = players.where((p) => !a.contains(p)).toList();
      if (a.length != 4 || !a.any((p) => p.position == 'setter') || !b.any((p) => p.position == 'setter')) continue;
      final candidate = CourtTeams(a,b);
      final gap = (candidate.strengthA-candidate.strengthB).abs();
      if (gap < best) best = gap;
    }
    expect((result.strengthA-result.strengthB).abs(), best);
  });
}
