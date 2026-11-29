import 'package:flutter_test/flutter_test.dart';

import 'package:kadro_kurucu_app/models/attendance.dart';
import 'package:kadro_kurucu_app/models/app_notification.dart';
import 'package:kadro_kurucu_app/models/formation.dart';
import 'package:kadro_kurucu_app/models/match_event.dart';
import 'package:kadro_kurucu_app/models/match_live_status.dart';
import 'package:kadro_kurucu_app/models/player.dart';
import 'package:kadro_kurucu_app/models/match_record.dart';
import 'package:kadro_kurucu_app/models/position.dart';
import 'package:kadro_kurucu_app/models/team_size.dart';
import 'package:kadro_kurucu_app/services/team_generator.dart';
import 'package:kadro_kurucu_app/services/auth_validation.dart';

void main() {
  test('Her takim boyutu icin taktikler gecerli slot sayisina sahiptir', () {
    for (final teamSize in TeamSize.values) {
      final formations = formationsFor(teamSize);
      expect(formations.length, greaterThanOrEqualTo(3));
      for (final formation in formations) {
        expect(formation.teamSize, teamSize);
        expect(formation.slots.length, teamSize.playersPerTeam);
        expect(formation.countForRole(TacticalRole.goalkeeper), 1);
        expect(formation.slots.map((slot) => slot.id).toSet().length, formation.slots.length);
      }
    }
  });

  test('Takim icinde iki oyuncunun saha slotu degistirilebilir', () {
    const first = Player(id: 101, name: 'Ali', position: Position.centerBack, rating: 4.0);
    const second = Player(id: 102, name: 'Mehmet', position: Position.leftBack, rating: 3.5);
    final formation = defaultFormationFor(TeamSize.six);
    final result = TeamResult(
      formation: formation,
      teamASlots: {'d1': first, 'd2': second},
      teamBSlots: const {},
    );
    final swapped = result.swapWithinTeam(TeamSide.a, 'd1', 'd2');
    expect(swapped.teamASlots['d1']?.id, second.id);
    expect(swapped.teamASlots['d2']?.id, first.id);
    expect(swapped.teamARating, result.teamARating);
  });

  test('Takim dengesi form bazli efektif rating kullanabilir', () {
    const first = Player(id: 201, name: 'Ali', position: Position.centerBack, rating: 3.0);
    const second = Player(id: 202, name: 'Mehmet', position: Position.centerBack, rating: 4.0);
    final formation = defaultFormationFor(TeamSize.six);
    final result = TeamResult(
      formation: formation,
      teamASlots: const {'d1': first},
      teamBSlots: const {'d1': second},
      balancingRatings: const {201: 4.2, 202: 3.8},
    );
    expect(result.teamARating, 4.2);
    expect(result.teamBRating, 3.8);
  });

  test('Oyuncu JSON roundtrip bilgileri korur', () {
    const player = Player(
      id: 7,
      name: 'Mert',
      position: Position.striker,
      rating: 4.5,
      isAvailableThisWeek: true,
      authUserId: 'auth-1',
    );
    final restored = Player.fromJson(player.toJson());
    expect(restored.id, player.id);
    expect(restored.name, player.name);
    expect(restored.position, player.position);
    expect(restored.rating, player.rating);
    expect(restored.isAvailableThisWeek, isTrue);
    expect(restored.authUserId, 'auth-1');
  });

  test('Mac eventleri gol, asist, kart ve katilim bilgisini korur', () {
    const a = Player(id: 1, name: 'Ali', position: Position.striker, rating: 4.0);
    const assist = Player(id: 3, name: 'Can', position: Position.midfield, rating: 4.0);
    const b = Player(id: 2, name: 'Veli', position: Position.goalkeeper, rating: 3.5);

    final completed = MatchRecord(
      id: 'm1',
      playedAt: DateTime(2026, 10, 14, 20),
      title: 'Carsamba Maci',
      venue: 'Arena',
      durationMinutes: 60,
      teamSizeLabel: '6v6',
      formationId: 'f',
      formationName: '1-2-2-1',
      teamASlots: const {'st': a, 'm1': assist},
      teamBSlots: const {'gk': b},
      scoreA: 3,
      scoreB: 2,
      goalsByPlayerId: const {1: 3},
      events: const [
        MatchEvent(
          type: MatchEventType.goal,
          playerId: 1,
          playerName: 'Ali',
          team: 'A',
          minute: 12,
          assistPlayerId: 3,
          assistPlayerName: 'Can',
        ),
        MatchEvent(type: MatchEventType.goal, playerId: 1, playerName: 'Ali', team: 'A', minute: 34),
        MatchEvent(type: MatchEventType.penaltyGoal, playerId: 1, playerName: 'Ali', team: 'A', minute: 38),
        MatchEvent(type: MatchEventType.ownGoal, playerId: 3, playerName: 'Can', team: 'A', minute: 40),
        MatchEvent(type: MatchEventType.yellowCard, playerId: 3, playerName: 'Can', team: 'A', minute: 41),
      ],
      attendanceByPlayerId: const {1: AttendanceStatus.going, 3: AttendanceStatus.going},
      balancePercent: 98,
      teamAColorValue: 0xFF1565C0,
      teamBColorValue: 0xFFC62828,
      isCompleted: true,
      mvpPlayerId: 1,
      mvpPlayerName: 'Ali',
    );

    expect(completed.playerWasWinner(a.id), isTrue);
    expect(completed.goalsForPlayer(a.id), 3);
    expect(completed.assistsForPlayer(assist.id), 1);
    expect(completed.cardsForPlayer(assist.id, MatchEventType.yellowCard), 1);
    expect(completed.penaltyGoalsForPlayer(a.id), 1);
    expect(completed.ownGoalsForPlayer(assist.id), 1);
    expect(completed.events.firstWhere((e) => e.type == MatchEventType.ownGoal).scoringTeam, 'B');
    expect(completed.playerWasMvp(a.id), isTrue);

    final restored = MatchRecord.fromJson(completed.toJson());
    expect(restored.venue, 'Arena');
    expect(restored.events.length, 5);
    expect(restored.goalEvents.first.minute, 12);
    expect(restored.goalEvents.first.assistPlayerId, 3);
    expect(restored.attendanceByPlayerId[1], AttendanceStatus.going);
    expect(restored.mvpPlayerId, 1);
  });

  test('Canli Mac 2.0 event metadata ve gol videosu JSON roundtrip korur', () {
    const event = MatchEvent(
      type: MatchEventType.substitution,
      clientEventId: 'event-1',
      playerId: 10,
      playerName: 'Cikan Oyuncu',
      team: 'A',
      minute: 35,
      relatedPlayerId: 11,
      relatedPlayerName: 'Giren Oyuncu',
      note: 'Taktik degisiklik',
    );
    final restored = MatchEvent.fromJson(event.toJson());
    expect(restored.type, MatchEventType.substitution);
    expect(restored.clientEventId, 'event-1');
    expect(restored.relatedPlayerId, 11);
    expect(restored.note, 'Taktik degisiklik');

    const goal = MatchEvent(
      type: MatchEventType.goal,
      clientEventId: 'goal-42',
      playerId: 42,
      playerName: 'Golcu',
      team: 'B',
      minute: 51,
      videoPath: 'm1/goal-42.mp4',
      videoDurationSeconds: 10,
    );
    final goalRestored = MatchEvent.fromJson(goal.toJson());
    expect(goalRestored.hasVideo, isTrue);
    expect(goalRestored.videoDurationSeconds, 10);
    expect(MatchEventType.penaltyMissed.affectsScore, isFalse);
    expect(MatchEventType.penaltySaved.affectsScore, isFalse);
  });

  test('Canli mac sayaci cache roundtrip ve elapsed hesabini korur', () {
    final started = DateTime(2026, 11, 19, 20, 0, 0);
    final match = MatchRecord(
      id: 'live-1',
      playedAt: started,
      title: 'Canli Test',
      teamSizeLabel: '6v6',
      formationId: 'f',
      formationName: '1-2-2-1',
      teamASlots: const {},
      teamBSlots: const {},
      scoreA: 1,
      scoreB: 0,
      goalsByPlayerId: const {},
      balancePercent: 100,
      teamAColorValue: 0xFF1565C0,
      teamBColorValue: 0xFFC62828,
      isCompleted: false,
      liveStatus: MatchLiveStatus.live,
      liveStartedAt: started,
      liveElapsedSeconds: 30,
    );

    expect(match.elapsedSecondsAt(started.add(const Duration(seconds: 45))), 75);
    final restored = MatchRecord.fromJson(match.toJson());
    expect(restored.liveStatus, MatchLiveStatus.live);
    expect(restored.liveElapsedSeconds, 30);
    expect(restored.liveStartedAt, started);
  });

  test('Auth giris ve kayit validasyonu temel hatalari yakalar', () {
    expect(
      AuthInputValidator.validateLogin(
        email: 'mumin@example.com',
        password: '12345678',
      ),
      isNull,
    );
    expect(
      AuthInputValidator.validateLogin(
        email: 'yanlis-mail',
        password: '12345678',
      ),
      isNotNull,
    );
    expect(
      AuthInputValidator.validateRegistration(
        email: 'mumin@example.com',
        password: '12345678',
        confirmation: '87654321',
      ),
      'Şifreler aynı değil.',
    );
    expect(
      AuthInputValidator.validatePassword('1234'),
      'Şifre en az 8 karakter olmalı.',
    );
  });

  test('Bildirim modeli okunmamis ve okundu durumunu korur', () {
    final item = AppNotification.fromMap({
      'id': 12,
      'user_id': 'user-1',
      'type': 'match_created',
      'title': 'Yeni maç',
      'body': 'Katılımını bildir.',
      'match_id': 'm12',
      'created_at': '2026-11-19T10:00:00Z',
      'read_at': null,
    });
    expect(item.isRead, isFalse);
    expect(item.matchId, 'm12');
    final read = item.copyWith(readAt: DateTime(2026, 11, 19, 12));
    expect(read.isRead, isTrue);
  });

}
