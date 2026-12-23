import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/models/attendance.dart';
import 'package:kadro_kurucu_app/models/formation.dart';
import 'package:kadro_kurucu_app/models/match_live_status.dart';
import 'package:kadro_kurucu_app/models/match_record.dart';
import 'package:kadro_kurucu_app/models/player.dart';
import 'package:kadro_kurucu_app/models/position.dart';
import 'package:kadro_kurucu_app/models/team_size.dart';
import 'package:kadro_kurucu_app/services/team_generator.dart';

void main() {
  Player p(int id, {bool football = true, double rating = 3.5}) => Player(id: id, name: 'P$id', position: Position.midfield, rating: rating, footballEnabled: football);
  final f = defaultFormationFor(TeamSize.six);
  final a = {for (var i = 0; i < f.slots.length; i++) f.slots[i].id: p(i+1)};
  final b = {for (var i = 0; i < f.slots.length; i++) f.slots[i].id: p(i+7)};
  final match = MatchRecord(id: 'm1', playedAt: DateTime(2026,12,15), title: 'Test', teamSizeLabel: '6v6', formationId: f.id, formationName: f.name, teamASlots: a, teamBSlots: b, scoreA: 0, scoreB: 0, goalsByPlayerId: const {}, balancePercent: 100, teamAColorValue: 0, teamBColorValue: 0, isCompleted: false, attendanceByPlayerId: {1: AttendanceStatus.going, 8: AttendanceStatus.maybe});
  test('legacy player JSON defaults to football, court-only survives cache', () {
    final old = p(1).toJson()..remove('footballEnabled');
    expect(Player.fromJson(old).footballEnabled, isTrue);
    expect(Player.fromJson(p(50, football: false).toJson()).footballEnabled, isFalse);
    expect(p(50, football: false).copyWith(name: 'Updated').footballEnabled, isFalse);
  });
  test('replace only one slot and preserve attendance and balance algorithm', () {
    final next = replacePlannedFootballPlayer(match, 1, p(50, rating: 5));
    expect(next.teamASlots[f.slots.first.id]!.id, 50);
    expect(next.teamBSlots, b);
    expect(next.allPlayers.length, 12);
    expect(next.allPlayers.map((p) => p.id).toSet().length, 12);
    expect(match.teamASlots[f.slots.first.id]!.id, 1);
    expect(next.attendanceByPlayerId[1], AttendanceStatus.notGoing);
    expect(next.attendanceByPlayerId[50], AttendanceStatus.going);
    expect(next.attendanceByPlayerId[8], AttendanceStatus.maybe);
    expect(next.balancePercent, lessThan(100));
    expect(next.balancePercent, TeamResult(formation: f, teamASlots: next.teamASlots, teamBSlots: next.teamBSlots).balancePercent);
  });
  test('reject wrong sport, duplicate, nonexistent outgoing, started or completed match', () {
    expect(() => replacePlannedFootballPlayer(match, 1, p(50, football: false)), throwsStateError);
    expect(() => replacePlannedFootballPlayer(match, 1, p(8)), throwsStateError);
    expect(() => replacePlannedFootballPlayer(match, 99, p(50)), throwsStateError);
    expect(() => replacePlannedFootballPlayer(match.copyWith(liveStatus: MatchLiveStatus.live), 1, p(50)), throwsStateError);
    expect(() => replacePlannedFootballPlayer(match.copyWith(isCompleted: true), 1, p(50)), throwsStateError);
    expect(() => replacePlannedFootballPlayer(match.copyWith(scoreA: 1), 1, p(50)), throwsStateError);
  });
}
