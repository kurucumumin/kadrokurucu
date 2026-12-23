import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kadro_kurucu_app/models/attendance.dart';
import 'package:kadro_kurucu_app/models/match_record.dart';
import 'package:kadro_kurucu_app/models/player.dart';
import 'package:kadro_kurucu_app/models/position.dart';
import 'package:kadro_kurucu_app/services/app_controller.dart';
import 'package:kadro_kurucu_app/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('withdrawing a response keeps roster and survives draft editing and cache', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());
    final c = AppController(storage);
    const p = Player(id: 1, name: 'Ali', position: Position.midfield, rating: 3);
    const other = Player(id: 2, name: 'Veli', position: Position.midfield, rating: 4);
    c.players = [p, other];
    c.selectedPlayerId = 1;
    final m = MatchRecord(id: 'm', playedAt: DateTime(2026,12,20), title: 'Test', teamSizeLabel: '6v6', formationId: 'f', formationName: 'F', teamASlots: const {'a': p}, teamBSlots: const {'b': other}, scoreA: 0, scoreB: 0, goalsByPlayerId: const {}, balancePercent: 100, teamAColorValue: 0, teamBColorValue: 0, isCompleted: false, attendanceByPlayerId: const {1: AttendanceStatus.going, 2: AttendanceStatus.maybe});
    c.matches = [m];
    await c.setAttendance(m, null);
    expect(c.matches.single.attendanceByPlayerId.containsKey(1), isFalse);
    expect(c.matches.single.containsPlayer(1), isTrue);
    expect(c.matches.single.attendanceByPlayerId[2], AttendanceStatus.maybe);
    expect(storage.loadMatches().single.attendanceByPlayerId.containsKey(1), isFalse);
    // Even an outdated builder draft must not reinstate an already withdrawn RSVP.
    await c.replaceDraftMatch(m.copyWith(title: 'Yeni'));
    expect(c.matches.single.attendanceByPlayerId.containsKey(1), isFalse);
    await c.setAttendance(m, AttendanceStatus.notGoing);
    expect(c.matches.single.attendanceByPlayerId[1], AttendanceStatus.notGoing);
    expect(c.matches.single.title, 'Yeni');
    c.dispose();
  });
}
