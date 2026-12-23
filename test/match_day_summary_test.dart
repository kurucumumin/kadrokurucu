import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/models/attendance.dart';
import 'package:kadro_kurucu_app/models/match_day_summary.dart';
import 'package:kadro_kurucu_app/models/match_record.dart';
import 'package:kadro_kurucu_app/models/player.dart';
import 'package:kadro_kurucu_app/models/position.dart';

MatchRecord sample({bool completed = false, Map<int, AttendanceStatus> attendance = const {}}) {
  Player p(int id) => Player(id: id, name: 'P$id', position: Position.midfield, rating: 3);
  return MatchRecord(id: 'match', playedAt: DateTime(2027, 1, 1), title: 'Test', teamSizeLabel: '2v2', formationId: 'f', formationName: 'f', teamASlots: {'1':p(1), '2':p(2)}, teamBSlots: {'3':p(3), '4':p(4)}, scoreA:0, scoreB:0, goalsByPlayerId:const {}, balancePercent:100, teamAColorValue:0xff0000ff, teamBColorValue:0xffff0000, attendanceByPlayerId:attendance, isCompleted:completed);
}
void main() {
  test('reserves do not inflate the confirmed starting lineup', () {
    final s = MatchDaySummary(sample(attendance: const {1:AttendanceStatus.going, 2:AttendanceStatus.maybe, 3:AttendanceStatus.notGoing, 5:AttendanceStatus.going, 6:AttendanceStatus.going}));
    expect(s.confirmed, 1); expect(s.reserveConfirmed, 2); expect(s.missingConfirmations, 3);
    expect(s.uncertain, 1); expect(s.absent, 1); expect(s.unanswered, 1); expect(s.needsReminder, isTrue);
  });
  test('completed match cannot request reminder', () {
    expect(MatchDaySummary(sample(completed:true)).needsReminder, isFalse);
  });
  test('withdrawn answer remains unanswered', () {
    final s = MatchDaySummary(sample()); expect(s.unanswered,4); expect(s.confirmed,0); expect(s.emptySlots,0);
  });
}
