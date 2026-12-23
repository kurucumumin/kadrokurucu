import 'attendance.dart';
import 'match_record.dart';

/// A confirmed slot counts only when its assigned player has confirmed.
/// Confirmed reserves are deliberately kept separate from the starting lineup.
class MatchDaySummary {
  MatchDaySummary(this.match);
  final MatchRecord match;
  Set<int> get rosterIds => match.allPlayers.map((p) => p.id).toSet();
  int get capacity {
    final size = int.tryParse(match.teamSizeLabel.split('v').first.trim());
    return size != null && size > 0 ? size * 2 : rosterIds.length;
  }
  int count(AttendanceStatus status) => rosterIds.where((id) => match.attendanceByPlayerId[id] == status).length;
  int get confirmed => count(AttendanceStatus.going);
  int get uncertain => count(AttendanceStatus.maybe);
  int get absent => count(AttendanceStatus.notGoing);
  int get unanswered => rosterIds.where((id) => !match.attendanceByPlayerId.containsKey(id)).length;
  int get reserveConfirmed => match.attendanceByPlayerId.entries.where((e) => e.value == AttendanceStatus.going && !rosterIds.contains(e.key)).length;
  int get missingConfirmations => (capacity - confirmed).clamp(0, capacity).toInt();
  int get emptySlots => (capacity - rosterIds.length).clamp(0, capacity).toInt();
  bool get needsReminder => !match.isCompleted && !match.isLive && !match.isLivePaused && (uncertain + unanswered > 0);
}
