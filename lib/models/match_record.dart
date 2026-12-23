import 'attendance.dart';
import 'match_event.dart';
import 'match_live_status.dart';
import 'player.dart';

class MatchRecord {
  final String id;
  final DateTime playedAt;
  final DateTime? createdAt;
  final String title;
  final String venue;
  final String notes;
  final String weatherCondition;
  final int? temperatureC;
  final int durationMinutes;
  final String teamSizeLabel;
  final String formationId;
  final String formationName;
  final Map<String, Player> teamASlots;
  final Map<String, Player> teamBSlots;
  final int scoreA;
  final int scoreB;
  final Map<int, int> goalsByPlayerId;
  final List<MatchEvent> events;
  final Map<int, AttendanceStatus> attendanceByPlayerId;
  final double balancePercent;
  final int teamAColorValue;
  final int teamBColorValue;
  final bool isCompleted;
  final MatchLiveStatus liveStatus;
  final DateTime? liveStartedAt;
  final int liveElapsedSeconds;
  final int? mvpPlayerId;
  final String? mvpPlayerName;
  final DateTime? mvpVotingEndsAt;
  final int mvpVoteCount;
  final bool mvpFinalized;
  bool get mvpResultPending => isCompleted && mvpVotingEndsAt != null && !mvpVotingOpen && !mvpFinalized;
  bool get mvpVotingOpen => isCompleted && mvpVotingEndsAt != null && DateTime.now().isBefore(mvpVotingEndsAt!);

  const MatchRecord({
    required this.id,
    required this.playedAt,
    this.createdAt,
    required this.title,
    this.venue = '',
    this.notes = '',
    this.weatherCondition = '',
    this.temperatureC,
    this.durationMinutes = 60,
    required this.teamSizeLabel,
    required this.formationId,
    required this.formationName,
    required this.teamASlots,
    required this.teamBSlots,
    required this.scoreA,
    required this.scoreB,
    required this.goalsByPlayerId,
    this.events = const [],
    this.attendanceByPlayerId = const {},
    required this.balancePercent,
    required this.teamAColorValue,
    required this.teamBColorValue,
    this.isCompleted = true,
    this.liveStatus = MatchLiveStatus.notStarted,
    this.liveStartedAt,
    this.liveElapsedSeconds = 0,
    this.mvpPlayerId,
    this.mvpPlayerName,
    this.mvpVotingEndsAt,
    this.mvpVoteCount = 0,
    this.mvpFinalized = false,
  });

  // Old local caches may not contain createdAt. App-generated match IDs
  // are microsecond timestamps; non-timestamp legacy IDs use playedAt.
  DateTime get listCreatedAt {
    if (createdAt != null) return createdAt!;
    final micros = int.tryParse(id);
    if (micros != null && micros >= 946684800000000 && micros < 4102444800000000) {
      return DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: true);
    }
    return playedAt;
  }

  static int newestCreatedFirst(MatchRecord a, MatchRecord b) {
    final byCreated = b.listCreatedAt.compareTo(a.listCreatedAt);
    if (byCreated != 0) return byCreated;
    return b.id.compareTo(a.id);
  }

  List<Player> get teamA => teamASlots.values.toList();
  List<Player> get teamB => teamBSlots.values.toList();
  List<Player> get allPlayers => [...teamA, ...teamB];
  bool get hasLineup => teamASlots.isNotEmpty || teamBSlots.isNotEmpty;
  bool get isLive => !isCompleted && liveStatus == MatchLiveStatus.live;
  bool get isLivePaused => !isCompleted && liveStatus == MatchLiveStatus.paused;

  int elapsedSecondsAt(DateTime now) {
    if (!isLive || liveStartedAt == null) return liveElapsedSeconds;
    final extra = now.toUtc().difference(liveStartedAt!.toUtc()).inSeconds;
    return liveElapsedSeconds + (extra < 0 ? 0 : extra);
  }

  List<MatchEvent> get goalEvents =>
      events.where((event) => event.type.creditsPlayerGoal).toList();

  List<MatchEvent> get scoringEvents =>
      events.where((event) => event.type.affectsScore).toList();

  bool containsPlayer(int playerId) =>
      teamA.any((p) => p.id == playerId) || teamB.any((p) => p.id == playerId);

  String? teamForPlayer(int playerId) {
    if (teamA.any((p) => p.id == playerId)) return 'A';
    if (teamB.any((p) => p.id == playerId)) return 'B';
    return null;
  }

  int goalsForPlayer(int playerId) => goalsByPlayerId[playerId] ?? 0;

  int assistsForPlayer(int playerId) => events
      .where((event) => event.type.allowsAssist && event.assistPlayerId == playerId)
      .length;

  int penaltyGoalsForPlayer(int playerId) => events
      .where((event) =>
          event.playerId == playerId && event.type == MatchEventType.penaltyGoal)
      .length;

  int ownGoalsForPlayer(int playerId) => events
      .where((event) =>
          event.playerId == playerId && event.type == MatchEventType.ownGoal)
      .length;

  bool playerWasMvp(int playerId) => mvpPlayerId == playerId;

  int cardsForPlayer(int playerId, MatchEventType type) =>
      events.where((event) => event.playerId == playerId && event.type == type).length;

  List<MatchEvent> eventsForTeam(String team) =>
      events.where((event) => event.team == team).toList();

  bool playerWasWinner(int playerId) {
    if (!isCompleted || scoreA == scoreB) return false;
    final inA = teamA.any((p) => p.id == playerId);
    return inA ? scoreA > scoreB : scoreB > scoreA;
  }

  bool playerWasLoser(int playerId) {
    if (!isCompleted || scoreA == scoreB) return false;
    final inA = teamA.any((p) => p.id == playerId);
    return inA ? scoreA < scoreB : scoreB < scoreA;
  }

  MatchRecord copyWith({
    DateTime? playedAt,
    DateTime? createdAt,
    String? title,
    String? venue,
    String? notes,
    String? weatherCondition,
    int? temperatureC,
    bool clearTemperature = false,
    int? durationMinutes,
    String? teamSizeLabel,
    String? formationId,
    String? formationName,
    Map<String, Player>? teamASlots,
    Map<String, Player>? teamBSlots,
    int? scoreA,
    int? scoreB,
    Map<int, int>? goalsByPlayerId,
    List<MatchEvent>? events,
    Map<int, AttendanceStatus>? attendanceByPlayerId,
    double? balancePercent,
    int? teamAColorValue,
    int? teamBColorValue,
    bool? isCompleted,
    MatchLiveStatus? liveStatus,
    DateTime? liveStartedAt,
    bool clearLiveStartedAt = false,
    int? liveElapsedSeconds,
    int? mvpPlayerId,
    String? mvpPlayerName,
    bool clearMvp = false,
  }) {
    return MatchRecord(
      id: id,
      playedAt: playedAt ?? this.playedAt,
      createdAt: createdAt ?? this.createdAt,
      title: title ?? this.title,
      venue: venue ?? this.venue,
      notes: notes ?? this.notes,
      weatherCondition: weatherCondition ?? this.weatherCondition,
      temperatureC: clearTemperature ? null : (temperatureC ?? this.temperatureC),
      durationMinutes: durationMinutes ?? this.durationMinutes,
      teamSizeLabel: teamSizeLabel ?? this.teamSizeLabel,
      formationId: formationId ?? this.formationId,
      formationName: formationName ?? this.formationName,
      teamASlots: teamASlots ?? Map<String, Player>.from(this.teamASlots),
      teamBSlots: teamBSlots ?? Map<String, Player>.from(this.teamBSlots),
      scoreA: scoreA ?? this.scoreA,
      scoreB: scoreB ?? this.scoreB,
      goalsByPlayerId:
          goalsByPlayerId ?? Map<int, int>.from(this.goalsByPlayerId),
      events: events ?? List<MatchEvent>.from(this.events),
      attendanceByPlayerId: attendanceByPlayerId ??
          Map<int, AttendanceStatus>.from(this.attendanceByPlayerId),
      balancePercent: balancePercent ?? this.balancePercent,
      teamAColorValue: teamAColorValue ?? this.teamAColorValue,
      teamBColorValue: teamBColorValue ?? this.teamBColorValue,
      isCompleted: isCompleted ?? this.isCompleted,
      liveStatus: liveStatus ?? this.liveStatus,
      liveStartedAt: clearLiveStartedAt
          ? null
          : (liveStartedAt ?? this.liveStartedAt),
      liveElapsedSeconds: liveElapsedSeconds ?? this.liveElapsedSeconds,
      mvpVotingEndsAt: mvpVotingEndsAt,
      mvpVoteCount: mvpVoteCount,
      mvpFinalized: mvpFinalized,
      mvpPlayerId: clearMvp ? null : (mvpPlayerId ?? this.mvpPlayerId),
      mvpPlayerName: clearMvp ? null : (mvpPlayerName ?? this.mvpPlayerName),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'playedAt': playedAt.toIso8601String(),
        'createdAt': createdAt?.toIso8601String(),
        'title': title,
        'venue': venue,
        'notes': notes,
        'weatherCondition': weatherCondition,
        'temperatureC': temperatureC,
        'durationMinutes': durationMinutes,
        'teamSizeLabel': teamSizeLabel,
        'formationId': formationId,
        'formationName': formationName,
        'teamASlots':
            teamASlots.map((key, value) => MapEntry(key, value.toJson())),
        'teamBSlots':
            teamBSlots.map((key, value) => MapEntry(key, value.toJson())),
        'scoreA': scoreA,
        'scoreB': scoreB,
        'goalsByPlayerId': goalsByPlayerId.map(
          (key, value) => MapEntry(key.toString(), value),
        ),
        'events': events.map((event) => event.toJson()).toList(),
        // Kept so v2.3 local caches remain readable if a user rolls back.
        'goalEvents': goalEvents.map((event) => event.toJson()).toList(),
        'attendanceByPlayerId': attendanceByPlayerId.map(
          (key, value) => MapEntry(key.toString(), value.dbValue),
        ),
        'balancePercent': balancePercent,
        'teamAColorValue': teamAColorValue,
        'teamBColorValue': teamBColorValue,
        'isCompleted': isCompleted,
        'liveStatus': liveStatus.dbValue,
        'liveStartedAt': liveStartedAt?.toIso8601String(),
        'liveElapsedSeconds': liveElapsedSeconds,
        'mvpVotingEndsAt': mvpVotingEndsAt?.toIso8601String(),
        'mvpVoteCount': mvpVoteCount,
        'mvpFinalized': mvpFinalized,
        'mvpPlayerId': mvpPlayerId,
        'mvpPlayerName': mvpPlayerName,
      };

  factory MatchRecord.fromJson(Map<String, dynamic> json) {
    Map<String, Player> parseSlots(dynamic value) {
      if (value is! Map) return {};
      return value.map<String, Player>(
        (key, playerJson) => MapEntry(
          key.toString(),
          Player.fromJson(Map<String, dynamic>.from(playerJson as Map)),
        ),
      );
    }

    final goalsRaw = json['goalsByPlayerId'];
    final goals = <int, int>{};
    if (goalsRaw is Map) {
      for (final entry in goalsRaw.entries) {
        final id = int.tryParse(entry.key.toString());
        if (id != null) goals[id] = (entry.value as num?)?.toInt() ?? 0;
      }
    }

    final attendance = <int, AttendanceStatus>{};
    final attendanceRaw = json['attendanceByPlayerId'];
    if (attendanceRaw is Map) {
      for (final entry in attendanceRaw.entries) {
        final id = int.tryParse(entry.key.toString());
        final status = attendanceStatusFromDb(entry.value?.toString());
        if (id != null && status != null) attendance[id] = status;
      }
    }

    final teamASlots = parseSlots(json['teamASlots']);
    final teamBSlots = parseSlots(json['teamBSlots']);
    final events = <MatchEvent>[];
    final eventsRaw = json['events'] is List ? json['events'] : json['goalEvents'];
    if (eventsRaw is List) {
      for (final raw in eventsRaw) {
        if (raw is Map) {
          events.add(MatchEvent.fromJson(Map<String, dynamic>.from(raw)));
        }
      }
    }

    if (goals.isEmpty && events.isNotEmpty) {
      for (final event in events.where((item) => item.type.creditsPlayerGoal)) {
        goals[event.playerId] = (goals[event.playerId] ?? 0) + 1;
      }
    }

    // Old local records contain only goal counts. Convert them to minute-unknown
    // goal events so the history remains compatible after the v2.8 migration.
    if (events.isEmpty && goals.isNotEmpty) {
      for (final entry in goals.entries) {
        Player? player;
        String team = 'A';
        for (final item in teamASlots.values) {
          if (item.id == entry.key) {
            player = item;
            team = 'A';
            break;
          }
        }
        if (player == null) {
          for (final item in teamBSlots.values) {
            if (item.id == entry.key) {
              player = item;
              team = 'B';
              break;
            }
          }
        }
        for (var i = 0; i < entry.value; i++) {
          events.add(
            MatchEvent(
              type: MatchEventType.goal,
              playerId: entry.key,
              playerName: player?.name ?? 'Oyuncu',
              team: team,
              minute: null,
            ),
          );
        }
      }
    }

    return MatchRecord(
      id: json['id']?.toString() ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      playedAt: DateTime.tryParse(json['playedAt']?.toString() ?? '') ??
          DateTime.now(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      title: json['title']?.toString() ?? 'Halı Saha Maçı',
      venue: json['venue']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      weatherCondition: json['weatherCondition']?.toString() ?? '',
      temperatureC: (json['temperatureC'] as num?)?.toInt(),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 60,
      teamSizeLabel: json['teamSizeLabel']?.toString() ?? '8v8',
      formationId: json['formationId']?.toString() ?? '',
      formationName: json['formationName']?.toString() ?? '',
      teamASlots: teamASlots,
      teamBSlots: teamBSlots,
      scoreA: (json['scoreA'] as num?)?.toInt() ?? 0,
      scoreB: (json['scoreB'] as num?)?.toInt() ?? 0,
      goalsByPlayerId: goals,
      events: events,
      attendanceByPlayerId: attendance,
      balancePercent: (json['balancePercent'] as num?)?.toDouble() ?? 100,
      teamAColorValue:
          (json['teamAColorValue'] as num?)?.toInt() ?? 0xFF1565C0,
      teamBColorValue:
          (json['teamBColorValue'] as num?)?.toInt() ?? 0xFFC62828,
      isCompleted: json.containsKey('isCompleted')
          ? json['isCompleted'] == true
          : true,
      liveStatus: matchLiveStatusFromDb(
        json['liveStatus']?.toString(),
        isCompleted: json.containsKey('isCompleted')
            ? json['isCompleted'] == true
            : true,
      ),
      liveStartedAt:
          DateTime.tryParse(json['liveStartedAt']?.toString() ?? ''),
      liveElapsedSeconds:
          (json['liveElapsedSeconds'] as num?)?.toInt() ?? 0,
      mvpVotingEndsAt: DateTime.tryParse(json['mvpVotingEndsAt']?.toString() ?? ''),
      mvpVoteCount: (json['mvpVoteCount'] as num?)?.toInt() ?? 0,
      mvpFinalized: json['mvpFinalized'] == true,
      mvpPlayerId: (json['mvpPlayerId'] as num?)?.toInt(),
      mvpPlayerName: json['mvpPlayerName']?.toString(),
    );
  }
}

class PlayerStatistics {
  final Player player;
  final int matches;
  final int wins;
  final int draws;
  final int losses;
  final int goals;
  final int assists;
  final int yellowCards;
  final int redCards;
  final int penaltyGoals;
  final int ownGoals;
  final int penaltyMisses;
  final int penaltySaves;
  final int injuries;
  final int mvpAwards;
  final double formRating;
  final double effectiveRating;

  const PlayerStatistics({
    required this.player,
    required this.matches,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.goals,
    this.assists = 0,
    this.yellowCards = 0,
    this.redCards = 0,
    this.penaltyGoals = 0,
    this.ownGoals = 0,
    this.penaltyMisses = 0,
    this.penaltySaves = 0,
    this.injuries = 0,
    this.mvpAwards = 0,
    this.formRating = 0,
    this.effectiveRating = 0,
  });

  double get winRate => matches == 0 ? 0 : (wins / matches) * 100;
  int get goalContributions => goals + assists;
}
