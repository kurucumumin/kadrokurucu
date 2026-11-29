enum MatchEventType {
  goal,
  penaltyGoal,
  ownGoal,
  yellowCard,
  redCard,
  substitution,
  injury,
  penaltyMissed,
  penaltySaved,
}

MatchEventType matchEventTypeFromDb(String? value) {
  return switch (value) {
    'penalty_goal' => MatchEventType.penaltyGoal,
    'own_goal' => MatchEventType.ownGoal,
    'yellow_card' => MatchEventType.yellowCard,
    'red_card' => MatchEventType.redCard,
    'substitution' => MatchEventType.substitution,
    'injury' => MatchEventType.injury,
    'penalty_missed' => MatchEventType.penaltyMissed,
    'penalty_saved' => MatchEventType.penaltySaved,
    _ => MatchEventType.goal,
  };
}

extension MatchEventTypeX on MatchEventType {
  String get dbValue => switch (this) {
        MatchEventType.goal => 'goal',
        MatchEventType.penaltyGoal => 'penalty_goal',
        MatchEventType.ownGoal => 'own_goal',
        MatchEventType.yellowCard => 'yellow_card',
        MatchEventType.redCard => 'red_card',
        MatchEventType.substitution => 'substitution',
        MatchEventType.injury => 'injury',
        MatchEventType.penaltyMissed => 'penalty_missed',
        MatchEventType.penaltySaved => 'penalty_saved',
      };

  String get label => switch (this) {
        MatchEventType.goal => 'Gol',
        MatchEventType.penaltyGoal => 'Penaltı Golü',
        MatchEventType.ownGoal => 'Kendi Kalesine Gol',
        MatchEventType.yellowCard => 'Sarı Kart',
        MatchEventType.redCard => 'Kırmızı Kart',
        MatchEventType.substitution => 'Oyuncu Değişikliği',
        MatchEventType.injury => 'Sakatlık',
        MatchEventType.penaltyMissed => 'Penaltı Kaçtı',
        MatchEventType.penaltySaved => 'Penaltı Kurtardı',
      };

  String get compactLabel => switch (this) {
        MatchEventType.goal => 'Gol',
        MatchEventType.penaltyGoal => 'Penaltı',
        MatchEventType.ownGoal => 'K.Kale',
        MatchEventType.yellowCard => 'Sarı',
        MatchEventType.redCard => 'Kırmızı',
        MatchEventType.substitution => 'Değişiklik',
        MatchEventType.injury => 'Sakatlık',
        MatchEventType.penaltyMissed => 'P. Kaçtı',
        MatchEventType.penaltySaved => 'P. Kurtardı',
      };

  String get symbol => switch (this) {
        MatchEventType.goal => '⚽',
        MatchEventType.penaltyGoal => '⚽P',
        MatchEventType.ownGoal => '↩️⚽',
        MatchEventType.yellowCard => '🟨',
        MatchEventType.redCard => '🟥',
        MatchEventType.substitution => '🔄',
        MatchEventType.injury => '🩹',
        MatchEventType.penaltyMissed => '❌⚽',
        MatchEventType.penaltySaved => '🧤',
      };

  bool get affectsScore => switch (this) {
        MatchEventType.goal ||
        MatchEventType.penaltyGoal ||
        MatchEventType.ownGoal => true,
        _ => false,
      };

  bool get creditsPlayerGoal =>
      this == MatchEventType.goal || this == MatchEventType.penaltyGoal;

  bool get allowsAssist => this == MatchEventType.goal;

  bool get supportsGoalVideo =>
      this == MatchEventType.goal || this == MatchEventType.penaltyGoal;

  bool get supportsRelatedPlayer =>
      this == MatchEventType.substitution ||
      this == MatchEventType.penaltyMissed ||
      this == MatchEventType.penaltySaved;
}

class MatchEvent {
  final MatchEventType type;
  final String clientEventId;
  final int playerId;
  final String playerName;
  final String team;
  final int? minute;
  final int? assistPlayerId;
  final String? assistPlayerName;
  final int? relatedPlayerId;
  final String? relatedPlayerName;
  final String? note;
  final String? videoPath;
  final int? videoDurationSeconds;

  const MatchEvent({
    this.type = MatchEventType.goal,
    this.clientEventId = '',
    required this.playerId,
    required this.playerName,
    required this.team,
    required this.minute,
    this.assistPlayerId,
    this.assistPlayerName,
    this.relatedPlayerId,
    this.relatedPlayerName,
    this.note,
    this.videoPath,
    this.videoDurationSeconds,
  });

  bool get isGoal => type.creditsPlayerGoal;
  bool get isScoreEvent => type.affectsScore;
  bool get hasVideo => videoPath != null && videoPath!.trim().isNotEmpty;

  /// `team` always identifies the team of the player attached to the event.
  /// For an own goal the score belongs to the opposite team.
  String? get scoringTeam {
    if (!type.affectsScore) return null;
    if (type == MatchEventType.ownGoal) return team == 'A' ? 'B' : 'A';
    return team;
  }

  MatchEvent copyWith({
    MatchEventType? type,
    String? clientEventId,
    int? playerId,
    String? playerName,
    String? team,
    int? minute,
    bool clearMinute = false,
    int? assistPlayerId,
    String? assistPlayerName,
    bool clearAssist = false,
    int? relatedPlayerId,
    String? relatedPlayerName,
    bool clearRelatedPlayer = false,
    String? note,
    bool clearNote = false,
    String? videoPath,
    int? videoDurationSeconds,
    bool clearVideo = false,
  }) {
    return MatchEvent(
      type: type ?? this.type,
      clientEventId: clientEventId ?? this.clientEventId,
      playerId: playerId ?? this.playerId,
      playerName: playerName ?? this.playerName,
      team: team ?? this.team,
      minute: clearMinute ? null : (minute ?? this.minute),
      assistPlayerId: clearAssist ? null : (assistPlayerId ?? this.assistPlayerId),
      assistPlayerName:
          clearAssist ? null : (assistPlayerName ?? this.assistPlayerName),
      relatedPlayerId: clearRelatedPlayer
          ? null
          : (relatedPlayerId ?? this.relatedPlayerId),
      relatedPlayerName: clearRelatedPlayer
          ? null
          : (relatedPlayerName ?? this.relatedPlayerName),
      note: clearNote ? null : (note ?? this.note),
      videoPath: clearVideo ? null : (videoPath ?? this.videoPath),
      videoDurationSeconds:
          clearVideo ? null : (videoDurationSeconds ?? this.videoDurationSeconds),
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type.dbValue,
        'clientEventId': clientEventId,
        'playerId': playerId,
        'playerName': playerName,
        'team': team,
        'minute': minute,
        'assistPlayerId': assistPlayerId,
        'assistPlayerName': assistPlayerName,
        'relatedPlayerId': relatedPlayerId,
        'relatedPlayerName': relatedPlayerName,
        'note': note,
        'videoPath': videoPath,
        'videoDurationSeconds': videoDurationSeconds,
      };

  factory MatchEvent.fromJson(Map<String, dynamic> json) {
    return MatchEvent(
      type: matchEventTypeFromDb(json['type']?.toString()),
      clientEventId: json['clientEventId']?.toString() ?? '',
      playerId: (json['playerId'] as num?)?.toInt() ?? 0,
      playerName: json['playerName']?.toString() ?? '',
      team: json['team']?.toString() ?? 'A',
      minute: (json['minute'] as num?)?.toInt(),
      assistPlayerId: (json['assistPlayerId'] as num?)?.toInt(),
      assistPlayerName: json['assistPlayerName']?.toString(),
      relatedPlayerId: (json['relatedPlayerId'] as num?)?.toInt(),
      relatedPlayerName: json['relatedPlayerName']?.toString(),
      note: json['note']?.toString(),
      videoPath: json['videoPath']?.toString(),
      videoDurationSeconds: (json['videoDurationSeconds'] as num?)?.toInt(),
    );
  }
}
