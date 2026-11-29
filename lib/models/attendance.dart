enum AttendanceStatus {
  going,
  maybe,
  notGoing,
}

AttendanceStatus? attendanceStatusFromDb(String? value) {
  return switch (value) {
    'going' => AttendanceStatus.going,
    'maybe' => AttendanceStatus.maybe,
    'not_going' => AttendanceStatus.notGoing,
    _ => null,
  };
}

extension AttendanceStatusX on AttendanceStatus {
  String get dbValue => switch (this) {
        AttendanceStatus.going => 'going',
        AttendanceStatus.maybe => 'maybe',
        AttendanceStatus.notGoing => 'not_going',
      };

  String get label => switch (this) {
        AttendanceStatus.going => 'Geliyorum',
        AttendanceStatus.maybe => 'Belirsiz',
        AttendanceStatus.notGoing => 'Gelemiyorum',
      };
}
