enum MatchLiveStatus {
  notStarted,
  live,
  paused,
  completed,
}

MatchLiveStatus matchLiveStatusFromDb(String? value, {bool isCompleted = false}) {
  if (isCompleted) return MatchLiveStatus.completed;
  return switch (value) {
    'live' => MatchLiveStatus.live,
    'paused' => MatchLiveStatus.paused,
    'completed' => MatchLiveStatus.completed,
    _ => MatchLiveStatus.notStarted,
  };
}

extension MatchLiveStatusX on MatchLiveStatus {
  String get dbValue => switch (this) {
        MatchLiveStatus.notStarted => 'not_started',
        MatchLiveStatus.live => 'live',
        MatchLiveStatus.paused => 'paused',
        MatchLiveStatus.completed => 'completed',
      };

  String get label => switch (this) {
        MatchLiveStatus.notStarted => 'Başlamadı',
        MatchLiveStatus.live => 'CANLI',
        MatchLiveStatus.paused => 'Duraklatıldı',
        MatchLiveStatus.completed => 'Tamamlandı',
      };

  bool get isRunning => this == MatchLiveStatus.live;
}


enum LiveMatchAction { start, pause, resume, finish }

extension LiveMatchActionX on LiveMatchAction {
  String get dbValue => switch (this) {
        LiveMatchAction.start => 'start',
        LiveMatchAction.pause => 'pause',
        LiveMatchAction.resume => 'resume',
        LiveMatchAction.finish => 'finish',
      };
}
