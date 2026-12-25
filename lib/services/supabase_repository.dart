import 'dart:typed_data';

import 'paged_read.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/attendance.dart';
import '../models/app_notification.dart';
import '../models/blocked_user.dart';
import '../models/match_event.dart';
import '../models/match_live_status.dart';
import '../models/match_record.dart';
import '../models/player.dart';
import '../models/player_invite.dart';
import '../models/position.dart';
import '../models/user_role.dart';

class SupabaseRepository {
  final SupabaseClient client;

  final SupabaseClient _session;
  final String? communityId;
  final String? _accountId;
  bool _closed = false;

  SupabaseRepository(this.client, {SupabaseClient? session, this.communityId})
      : _session = session ?? client,
        _accountId = communityId == null ? null : (session ?? client).auth.currentUser?.id;

  User? get _currentUser {
    if (_closed) return null;
    final user = _session.auth.currentUser;
    if (communityId != null && user?.id != _accountId) return null;
    return user;
  }

  Future<Map<String, dynamic>> portal(String op, [Map<String, dynamic> args = const {}]) async {
    final result = await client.rpc('community_portal_v320', params: {'op': op, 'args': args});
    return Map<String, dynamic>.from(result as Map);
  }

  void closeScope() {
    _closed = true;
    // The scoped client is disposed by AccessGate, which removes its channels.
    _notificationChannel = null;
  }

  bool get hasAuthenticatedUser => _currentUser != null;
  String? get currentUserId => _currentUser?.id;
  String? get currentUserEmail => _currentUser?.email;

  Stream<AuthState> get authChanges => _session.auth.onAuthStateChange;

  Future<AuthResponse> signUpWithPassword({
    required String email,
    required String password,
  }) {
    return _session.auth.signUp(
      email: email.trim(),
      password: password,
    );
  }

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) {
    return _session.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signOut() => _session.auth.signOut();


  Future<void> deleteCurrentAccount() async {
    if (!hasAuthenticatedUser) {
      throw StateError('Silinecek aktif hesap bulunamadı.');
    }
    final response = await _session.functions.invoke('delete-account');
    if (response.status < 200 || response.status >= 300) {
      throw StateError('Hesap silinemedi. Lütfen tekrar dene.');
    }
  }

  Future<void> reportGoalVideo({
    required String matchId,
    required String eventId,
    required String videoPath,
    required String reason,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw StateError('İçerik bildirmek için giriş yapmalısın.');
    await client.from('content_reports').insert({
      'reporter_user_id': userId,
      'match_id': matchId,
      'event_id': eventId,
      'video_path': videoPath,
      'reason': reason,
      'status': 'open',
    });
  }

  Future<String> blockGoalVideoUploader(String videoPath) async {
    if (!hasAuthenticatedUser) {
      throw StateError('Kullanıcı engellemek için giriş yapmalısın.');
    }
    final result = await client.rpc(
      'block_goal_video_uploader_v214',
      params: {'p_video_path': videoPath},
    );
    return result?.toString() ?? 'Kullanıcı';
  }

  Future<List<BlockedUser>> fetchBlockedUsers() async {
    final userId = currentUserId;
    if (userId == null) return const [];
    final rows = await client
        .from('blocked_users')
        .select('blocked_user_id,blocked_user_name,created_at')
        .eq('blocker_user_id', userId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((raw) {
          final row = Map<String, dynamic>.from(raw as Map);
          return BlockedUser(
            userId: row['blocked_user_id']?.toString() ?? '',
            displayName: row['blocked_user_name']?.toString() ?? 'Kullanıcı',
            createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal(),
          );
        })
        .where((item) => item.userId.isNotEmpty)
        .toList();
  }

  Future<void> unblockUser(String blockedUserId) async {
    final userId = currentUserId;
    if (userId == null) throw StateError('Giriş yapmalısın.');
    await client
        .from('blocked_users')
        .delete()
        .eq('blocker_user_id', userId)
        .eq('blocked_user_id', blockedUserId);
  }

  AppUser _memberFromRow(Map<String, dynamic> row) => AppUser(
    userId: row['user_id'].toString(),
    email: row['user_id'] == currentUserId ? currentUserEmail ?? '' : '',
    role: userRoleFromDb(row['role']?.toString()),
    playerId: (row['player_id'] as num?)?.toInt(),
    isOwner: row['owner'] == true,
    displayName: row['display_name']?.toString(),
  );

  Future<AppUser?> fetchCurrentAppUser() async {
    final id = currentUserId;
    if (id == null || communityId == null) return null;
    final result = await portal('members');
    for (final item in (result['members'] as List? ?? const [])) {
      final row = Map<String, dynamic>.from(item as Map);
      if (row['user_id'] == id) return _memberFromRow(row);
    }
    return null;
  }

  Future<List<AppUser>> fetchAppUsers() async {
    if (communityId == null || !hasAuthenticatedUser) return const [];
    final result = await portal('members');
    return (result['members'] as List? ?? const [])
        .map((item) => _memberFromRow(Map<String, dynamic>.from(item as Map)))
        .toList()
      ..sort((a, b) => (a.displayName ?? a.userId).compareTo(b.displayName ?? b.userId));
  }

  Future<void> setUserRole(String userId, UserRole role) async {
    final group = communityId;
    if (group == null) throw StateError('Topluluk seçilmeli.');
    await portal('role', {'group_id': group, 'user_id': userId, 'role': role.dbValue});
  }

  Future<List<Player>> fetchPlayers() async {
    return readAllPages<Player>((offset, end) async {
      final rows = await client.from('players')
          .select('id,name,position,rating,auth_user_id,football_enabled,additional_positions')
          .order('name').order('id').range(offset, end);
      return rows.map<Player>(_playerFromRow).toList();
    }, keyOf: (player) => player.id);
  }

  Future<Player> addPlayer({
    required String name,
    required Position position,
    required double rating,
    List<Position> additionalPositions = const [],
  }) async {
    final row = await client.rpc('add_football_player_v312', params: {
      'p_name': name.trim(), 'p_position': position.name, 'p_rating': rating,
      'p_extra': additionalPositions.where((p) => p != position).toSet().map((p) => p.name).toList(),
    }).single();

    return _playerFromRow(row);
  }

  Future<Player> updatePlayer(Player player) async {
    final row = await client
        .from('players')
        .update({
          'name': player.name.trim(),
          'position': player.position.name,
          'additional_positions': player.positions.where((p) => p != player.position).map((p) => p.name).toList(),
          'rating': player.rating,
        })
        .eq('id', player.id)
        .select('id,name,position,rating,auth_user_id,football_enabled,additional_positions')
        .single();

    return _playerFromRow(row);
  }

  Future<void> deletePlayer(int id) async {
    await client.from('players').update({'football_enabled': false}).eq('id', id).select('id').single();
  }

  Future<List<MatchRecord>> fetchMatches({String? matchId}) async {
    const columns = '''
      id,
      played_at,
      created_at,
      title,
      venue,
      notes,
      weather_condition,
      temperature_c,
      duration_minutes,
      mvp_player_id,
      mvp_player_name,
      mvp_voting_ends_at,
      mvp_vote_count,
      mvp_finalized,
      team_size_label,
      formation_id,
      formation_name,
      score_a,
      score_b,
      is_completed,
      live_status,
      live_started_at,
      live_elapsed_seconds,
      balance_percent,
      team_a_color_value,
      team_b_color_value,
      match_players (
        player_snapshot_id,
        player_name,
        player_position,
        player_rating,
        team,
        slot_id,
        goals
      ),
      match_events (
        event_type,
        client_event_id,
        player_snapshot_id,
        player_name,
        assist_player_snapshot_id,
        assist_player_name,
        related_player_snapshot_id,
        related_player_name,
        note,
        video_path,
        video_duration_seconds,
        team,
        minute
      ),
      match_attendance (
        player_id,
        status
      )
    ''';
    if (matchId != null) {
      final rows = await client.from('matches').select(columns).eq('id', matchId);
      return rows.map<MatchRecord>(_matchFromRow).toList();
    }
    return readAllPages<MatchRecord>(
      (offset, end) async {
        final rows = await client.from('matches').select(columns)
            .order('played_at', ascending: false)
            .order('id', ascending: false)
            .range(offset, end);
        return rows.map<MatchRecord>(_matchFromRow).toList();
      },
      keyOf: (match) => match.id,
    );
  }

  Future<void> saveMatch(MatchRecord match) async {
    await client.from('matches').insert({
      'id': match.id,
      'played_at': match.playedAt.toUtc().toIso8601String(),
      'title': match.title,
      'venue': match.venue.trim(),
      'notes': match.notes.trim(),
      'weather_condition': match.weatherCondition,
      'temperature_c': match.temperatureC,
      'duration_minutes': match.durationMinutes,
      'mvp_player_id': match.mvpPlayerId,
      'mvp_player_name': match.mvpPlayerName,
      'team_size_label': match.teamSizeLabel,
      'formation_id': match.formationId,
      'formation_name': match.formationName,
      'score_a': match.scoreA,
      'score_b': match.scoreB,
      'is_completed': match.isCompleted,
      'live_status': match.liveStatus.dbValue,
      'live_started_at': match.liveStartedAt?.toUtc().toIso8601String(),
      'live_elapsed_seconds': match.liveElapsedSeconds,
      'balance_percent': match.balancePercent,
      'team_a_color_value': match.teamAColorValue,
      'team_b_color_value': match.teamBColorValue,
    });

    final members = _memberRows(match);
    try {
      if (members.isNotEmpty) {
        await client.from('match_players').insert(members);
      }
      if (match.events.isNotEmpty) {
        await client.from('match_events').insert(_eventRows(match));
      }
      final attendance = _attendanceRows(match);
      if (attendance.isNotEmpty) {
        await client.from('match_attendance').upsert(
              attendance,
              onConflict: 'match_id,player_id',
            );
      }
    } catch (_) {
      try {
        await client.from('matches').delete().eq('id', match.id);
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> replaceDraftMatch(MatchRecord match) async {
    if (match.isCompleted) {
      throw ArgumentError('Tamamlanmış maç taslak olarak güncellenemez.');
    }

    await client.from('matches').update({
      'played_at': match.playedAt.toUtc().toIso8601String(),
      'title': match.title,
      'venue': match.venue.trim(),
      'notes': match.notes.trim(),
      'weather_condition': match.weatherCondition,
      'temperature_c': match.temperatureC,
      'duration_minutes': match.durationMinutes,
      'mvp_player_id': null,
      'mvp_player_name': null,
      'team_size_label': match.teamSizeLabel,
      'formation_id': match.formationId,
      'formation_name': match.formationName,
      'score_a': 0,
      'score_b': 0,
      'is_completed': false,
      'live_status': 'not_started',
      'live_started_at': null,
      'live_elapsed_seconds': 0,
      'balance_percent': match.balancePercent,
      'team_a_color_value': match.teamAColorValue,
      'team_b_color_value': match.teamBColorValue,
    }).eq('id', match.id);

    await client.from('match_events').delete().eq('match_id', match.id);
    await client.from('match_players').delete().eq('match_id', match.id);
    final members = _memberRows(match);
    if (members.isNotEmpty) {
      await client.from('match_players').insert(members);
    }
    // Attendance is an independent RSVP record. Never overwrite it when regenerating a roster.
  }

  Future<void> replacePlannedPlayer(MatchRecord before, int outgoing, int incoming, double balance) async {
    await client.rpc('replace_football_player_v301', params: {
      'p_match_id': before.id, 'p_out': outgoing, 'p_in': incoming,
      'p_expected': {for (final e in before.teamASlots.entries) 'A:${e.key}': e.value.id,
        for (final e in before.teamBSlots.entries) 'B:${e.key}': e.value.id},
      'p_balance': balance,
    });
  }

  Future<void> savePlannedLayout(MatchRecord before, MatchRecord after) async {
    Map<String,int> slots(MatchRecord match) => {
      for (final e in match.teamASlots.entries) 'A:${e.key}': e.value.id,
      for (final e in match.teamBSlots.entries) 'B:${e.key}': e.value.id,
    };
    await client.rpc('save_football_layout_v312', params: {
      'p_match_id': before.id, 'p_expected': slots(before),
      'p_next': slots(after), 'p_balance': after.balancePercent,
    });
  }

  Future<void> renameMatch(String id, String title) async {
    await client.from('matches').update({'title': title}).eq('id', id).select('id').single();
  }

  Future<void> heartbeat() async {
    await client.rpc('member_heartbeat_v312');
  }

  Future<Map<String, dynamic>> memberCounts() async {
    final data = await client.rpc('member_counts_v312');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> swapCompletedPlayers(String matchId, int first, int second) async {
    await client.rpc('swap_completed_match_players_v215', params: {
      'p_match_id': matchId, 'p_first': first, 'p_second': second,
    });
  }

  Future<void> updateMatchResult(MatchRecord match) async {
    if (!match.isCompleted) {
      throw ArgumentError('Skor güncellemesinde maç tamamlanmış olmalıdır.');
    }

    await client.rpc(
      'update_match_result_v28',
      params: {
        'p_match_id': match.id,
        'p_score_a': match.scoreA,
        'p_score_b': match.scoreB,
        'p_events': match.events
            .map(
              (event) => {
                'type': event.type.dbValue,
                'client_event_id': event.clientEventId,
                'player_id': event.playerId,
                'player_name': event.playerName,
                'assist_player_id': event.assistPlayerId,
                'assist_player_name': event.assistPlayerName,
                'related_player_id': event.relatedPlayerId,
                'related_player_name': event.relatedPlayerName,
                'note': event.note,
                'video_path': event.videoPath,
                'video_duration_seconds': event.videoDurationSeconds,
                'team': event.team,
                'minute': event.minute,
              },
            )
            .toList(),
      },
    );
  }

  Future<MatchRecord> setLiveMatchState(
    MatchRecord match,
    LiveMatchAction action,
  ) async {
    final row = await client.rpc(
      'set_match_live_state_v211',
      params: {
        'p_match_id': match.id,
        'p_action': action.dbValue,
      },
    );

    final data = row is List && row.isNotEmpty
        ? Map<String, dynamic>.from(row.first as Map)
        : Map<String, dynamic>.from(row as Map);

    return match.copyWith(
      isCompleted: data['is_completed'] == true,
      liveStatus: matchLiveStatusFromDb(
        data['live_status']?.toString(),
        isCompleted: data['is_completed'] == true,
      ),
      liveStartedAt: DateTime.tryParse(
        data['live_started_at']?.toString() ?? '',
      )?.toLocal(),
      clearLiveStartedAt: data['live_started_at'] == null,
      liveElapsedSeconds:
          (data['live_elapsed_seconds'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> saveLiveMatchProgress(MatchRecord match) async {
    await client.rpc(
      'save_live_match_progress_v211',
      params: {
        'p_match_id': match.id,
        'p_score_a': match.scoreA,
        'p_score_b': match.scoreB,
        'p_events': match.events
            .map(
              (event) => {
                'type': event.type.dbValue,
                'client_event_id': event.clientEventId,
                'player_id': event.playerId,
                'player_name': event.playerName,
                'assist_player_id': event.assistPlayerId,
                'assist_player_name': event.assistPlayerName,
                'related_player_id': event.relatedPlayerId,
                'related_player_name': event.relatedPlayerName,
                'note': event.note,
                'video_path': event.videoPath,
                'video_duration_seconds': event.videoDurationSeconds,
                'team': event.team,
                'minute': event.minute,
              },
            )
            .toList(),
      },
    );
  }

  Future<Map<String, int>> fetchMyMvpVotes() async {
    final user = _currentUser;
    if (user == null) return const {};
    final rows = await client
        .from('match_mvp_votes')
        .select('match_id,player_id')
        .eq('voter_user_id', user.id);
    return {
      for (final row in rows)
        if (row['match_id'] != null && row['player_id'] is num)
          row['match_id'].toString(): (row['player_id'] as num).toInt(),
    };
  }

  /// The server checks the Admin role and reads only the requested football match.
  Future<List<Map<String, dynamic>>> fetchAdminMvpReport(String matchId) async {
    final result = await client.rpc(
      'football_mvp_admin_report_v3013',
      params: {'p_match_id': matchId},
    );
    return (result as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<void> castMvpVote({
    required String matchId,
    required int playerId,
  }) async {
    final user = _currentUser;
    if (user == null) throw StateError('MVP oyu için giriş yapmalısın.');
    await client.from('match_mvp_votes').upsert(
      {
        'match_id': matchId,
        'voter_user_id': user.id,
        'player_id': playerId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'match_id,voter_user_id',
    );
  }

  Future<void> setAttendance({
    required String matchId,
    required int playerId,
    required AttendanceStatus? status,
  }) async {
    if (status == null) {
      await client.from('match_attendance').delete().eq('match_id', matchId).eq('player_id', playerId);
      final remaining = await client.from('match_attendance').select('player_id').eq('match_id', matchId).eq('player_id', playerId).maybeSingle();
      if (remaining != null) throw StateError('Katılım kaydı kaldırılamadı.');
      return;
    }
    await client.from('match_attendance').upsert(
      {
        'match_id': matchId,
        'player_id': playerId,
        'status': status.dbValue,
        'responded_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'match_id,player_id',
    );
  }


  Future<List<AppNotification>> fetchNotifications({int limit = 60}) async {
    if (!hasAuthenticatedUser || communityId == null) return const [];
    final rows = await client
        .from('notifications')
        .select('id,user_id,type,title,body,match_id,read_at,created_at')
        .eq('community_id', communityId!)
        .order('created_at', ascending: false)
        .limit(limit);
    return rows
        .map<AppNotification>(
          (row) => AppNotification.fromMap(Map<String, dynamic>.from(row)),
        )
        .toList();
  }

  Future<void> markNotificationRead(int id) async {
    if (!hasAuthenticatedUser || communityId == null) return;
    await client
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id).eq('community_id', communityId!);
  }

  Future<void> markAllNotificationsRead() async {
    if (!hasAuthenticatedUser || communityId == null) return;
    await client.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()})
      .eq('community_id', communityId!).eq('user_id', currentUserId!).isFilter('read_at', null);
  }

  Future<int> sendAttendanceReminder(String matchId) async {
    final result = await client.rpc(
      'send_attendance_reminder_v212',
      params: {'p_match_id': matchId},
    );
    if (result is num) return result.toInt();
    if (result is List && result.isNotEmpty && result.first is num) {
      return (result.first as num).toInt();
    }
    return 0;
  }

  RealtimeChannel? _notificationChannel;

  Future<void> subscribeNotifications(
    void Function(AppNotification notification) onInsert,
  ) async {
    await unsubscribeNotifications();
    if (!hasAuthenticatedUser || communityId == null || _closed) return;

    final channel = client
        .channel('notifications-${currentUserId ?? 'user'}-$communityId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          callback: (payload) {
            final row = Map<String, dynamic>.from(payload.newRecord);
            if (_closed || row['community_id'] != communityId || row['user_id'] != currentUserId) return;
            onInsert(AppNotification.fromMap(row));
          },
        );
    _notificationChannel = channel;
    channel.subscribe();
  }

  Future<void> unsubscribeNotifications() async {
    final channel = _notificationChannel;
    if (channel == null) return;
    _notificationChannel = null;
    await client.removeChannel(channel);
  }

  Future<PlayerInvite> createPlayerInvite(int playerId) async {
    final result = await client.rpc(
      'create_player_invite_v213',
      params: {'p_player_id': playerId},
    );
    final data = result is List && result.isNotEmpty
        ? Map<String, dynamic>.from(result.first as Map)
        : Map<String, dynamic>.from(result as Map);
    return PlayerInvite.fromMap(data);
  }

  Future<AppUser> redeemPlayerInvite(String code) async {
    final status = await client.rpc(
      'redeem_player_invite_v2201',
      params: {'p_code': code.trim().toUpperCase()},
    );
    if (status != 'ok') {
      throw StateError(status == 'limited' ? 'invite_attempt_limit' : 'invite_invalid');
    }
    final profile = await fetchCurrentAppUser();
    if (profile == null || profile.playerId == null) {
      throw StateError('Davet kodu kullanıldı ancak oyuncu profili bağlanamadı.');
    }
    return profile;
  }

  Future<String> uploadGoalVideo({
    required String matchId,
    required String eventId,
    required Uint8List bytes,
    required String fileName,
    required int durationSeconds,
  }) async {
    if (!hasAuthenticatedUser) {
      throw StateError('Gol videosu yüklemek için giriş yapmalısın.');
    }
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : 'mp4';
    final safeExtension = {'mp4', 'mov', 'webm', 'm4v'}.contains(extension)
        ? extension
        : 'mp4';
    final path = '$matchId/$eventId.$safeExtension';
    final contentType = switch (safeExtension) {
      'mov' => 'video/quicktime',
      'webm' => 'video/webm',
      'm4v' => 'video/x-m4v',
      _ => 'video/mp4',
    };
    await client.storage.from('goal-videos').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            cacheControl: '3600',
            upsert: true,
            contentType: contentType,
          ),
        );
    return path;
  }

  Future<void> deleteGoalVideo(String path) async {
    if (path.trim().isEmpty) return;
    await client.storage.from('goal-videos').remove([path]);
  }

  Future<String> createGoalVideoSignedUrl(String path) {
    return client.storage.from('goal-videos').createSignedUrl(path, 600);
  }

  Future<void> deleteMatch(String id) async {
    await client.from('matches').delete().eq('id', id);
  }

  Future<void> migrateLocalData({
    required List<Player> players,
    required List<MatchRecord> matches,
  }) async {
    if (players.isEmpty && matches.isEmpty) return;

    final playerRows = players
        .map(
          (player) => {
            'id': player.id,
            'name': player.name.trim(),
            'position': player.position.name,
          'additional_positions': player.positions.where((p) => p != player.position).map((p) => p.name).toList(),
            'rating': player.rating,
          },
        )
        .toList();

    try {
      if (playerRows.isNotEmpty) {
        await client.from('players').insert(playerRows);
      }
      for (final match in matches) {
        await saveMatch(match);
      }
    } catch (_) {
      for (final match in matches) {
        try {
          await client.from('matches').delete().eq('id', match.id);
        } catch (_) {}
      }
      if (players.isNotEmpty) {
        try {
          await client
              .from('players')
              .delete()
              .inFilter('id', players.map((player) => player.id).toList());
        } catch (_) {}
      }
      rethrow;
    }
  }

  List<Map<String, dynamic>> _memberRows(MatchRecord match) {
    final members = <Map<String, dynamic>>[];

    void addTeam(Map<String, Player> slots, String team) {
      for (final entry in slots.entries) {
        final player = entry.value;
        members.add({
          'match_id': match.id,
          'player_id': player.id,
          'player_snapshot_id': player.id,
          'player_name': player.name,
          'player_position': player.position.name,
          'player_rating': player.rating,
          'team': team,
          'slot_id': entry.key,
          'goals': match.goalsByPlayerId[player.id] ?? 0,
        });
      }
    }

    addTeam(match.teamASlots, 'A');
    addTeam(match.teamBSlots, 'B');
    return members;
  }

  List<Map<String, dynamic>> _eventRows(MatchRecord match) {
    return match.events
        .map(
          (event) => {
            'match_id': match.id,
            'event_type': event.type.dbValue,
            'client_event_id': event.clientEventId.isEmpty ? null : event.clientEventId,
            'player_snapshot_id': event.playerId,
            'player_name': event.playerName,
            'assist_player_snapshot_id': event.assistPlayerId,
            'assist_player_name': event.assistPlayerName,
            'related_player_snapshot_id': event.relatedPlayerId,
            'related_player_name': event.relatedPlayerName,
            'note': event.note,
            'video_path': event.videoPath,
            'video_duration_seconds': event.videoDurationSeconds,
            'team': event.team,
            'minute': event.minute,
          },
        )
        .toList();
  }

  List<Map<String, dynamic>> _attendanceRows(MatchRecord match) {
    final map = Map<int, AttendanceStatus>.from(match.attendanceByPlayerId);
    for (final player in match.allPlayers) {
      map.putIfAbsent(player.id, () => AttendanceStatus.going);
    }
    return map.entries
        .map(
          (entry) => {
            'match_id': match.id,
            'player_id': entry.key,
            'status': entry.value.dbValue,
          },
        )
        .toList();
  }

  Player _playerFromRow(Map<String, dynamic> row) {
    final rawPosition = row['position']?.toString();
    final position = Position.values.firstWhere(
      (item) => item.name == rawPosition,
      orElse: () => Position.midfield,
    );

    return Player(
      footballEnabled: row['football_enabled'] as bool? ?? true,
      id: (row['id'] as num).toInt(),
      name: row['name']?.toString() ?? '',
      position: position,
      additionalPositions: parseAdditionalPositions(row['additional_positions'], position),
      rating: (row['rating'] as num?)?.toDouble() ?? 3.0,
      isAvailableThisWeek: false,
      authUserId: row['auth_user_id']?.toString(),
    );
  }

  MatchRecord _matchFromRow(Map<String, dynamic> row) {
    final teamASlots = <String, Player>{};
    final teamBSlots = <String, Player>{};
    final goals = <int, int>{};
    final events = <MatchEvent>[];
    final attendance = <int, AttendanceStatus>{};

    final members = row['match_players'];
    if (members is List) {
      for (final raw in members) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final rawPosition = item['player_position']?.toString();
        final position = Position.values.firstWhere(
          (value) => value.name == rawPosition,
          orElse: () => Position.midfield,
        );
        final snapshotId = (item['player_snapshot_id'] as num?)?.toInt() ?? 0;
        final player = Player(
          id: snapshotId,
          name: item['player_name']?.toString() ?? '',
          position: position,
          rating: (item['player_rating'] as num?)?.toDouble() ?? 3.0,
          isAvailableThisWeek: false,
        );
        final slotId = item['slot_id']?.toString() ?? '';
        if (item['team']?.toString() == 'A') {
          teamASlots[slotId] = player;
        } else {
          teamBSlots[slotId] = player;
        }
        final goalCount = (item['goals'] as num?)?.toInt() ?? 0;
        if (goalCount > 0) goals[snapshotId] = goalCount;
      }
    }

    final eventRows = row['match_events'];
    if (eventRows is List) {
      for (final raw in eventRows) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        events.add(
          MatchEvent(
            type: matchEventTypeFromDb(item['event_type']?.toString()),
            clientEventId: item['client_event_id']?.toString() ?? '',
            playerId: (item['player_snapshot_id'] as num?)?.toInt() ?? 0,
            playerName: item['player_name']?.toString() ?? '',
            assistPlayerId:
                (item['assist_player_snapshot_id'] as num?)?.toInt(),
            assistPlayerName: item['assist_player_name']?.toString(),
            relatedPlayerId:
                (item['related_player_snapshot_id'] as num?)?.toInt(),
            relatedPlayerName: item['related_player_name']?.toString(),
            note: item['note']?.toString(),
            videoPath: item['video_path']?.toString(),
            videoDurationSeconds:
                (item['video_duration_seconds'] as num?)?.toInt(),
            team: item['team']?.toString() ?? 'A',
            minute: (item['minute'] as num?)?.toInt(),
          ),
        );
      }
    }

    final attendanceRows = row['match_attendance'];
    if (attendanceRows is List) {
      for (final raw in attendanceRows) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final playerId = (item['player_id'] as num?)?.toInt();
        final status = attendanceStatusFromDb(item['status']?.toString());
        if (playerId != null && status != null) attendance[playerId] = status;
      }
    }

    if (goals.isEmpty && events.isNotEmpty) {
      for (final event in events.where((event) => event.type.creditsPlayerGoal)) {
        goals[event.playerId] = (goals[event.playerId] ?? 0) + 1;
      }
    }

    if (events.isEmpty && goals.isNotEmpty) {
      for (final entry in goals.entries) {
        Player? player;
        var team = 'A';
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
              playerId: entry.key,
              playerName: player?.name ?? 'Oyuncu',
              team: team,
              minute: null,
            ),
          );
        }
      }
    }

    events.sort((a, b) {
      if (a.minute == null && b.minute == null) return 0;
      if (a.minute == null) return 1;
      if (b.minute == null) return -1;
      return a.minute!.compareTo(b.minute!);
    });

    return MatchRecord(
      id: row['id']?.toString() ?? '',
      playedAt:
          DateTime.tryParse(row['played_at']?.toString() ?? '')?.toLocal() ??
              DateTime.now(),
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? ''),
      title: row['title']?.toString() ?? 'Halı Saha Maçı',
      venue: row['venue']?.toString() ?? '',
      notes: row['notes']?.toString() ?? '',
      weatherCondition: row['weather_condition']?.toString() ?? '',
      temperatureC: (row['temperature_c'] as num?)?.toInt(),
      durationMinutes: (row['duration_minutes'] as num?)?.toInt() ?? 60,
      mvpVotingEndsAt: DateTime.tryParse(row['mvp_voting_ends_at']?.toString() ?? ''),
      mvpVoteCount: (row['mvp_vote_count'] as num?)?.toInt() ?? 0,
      mvpFinalized: row['mvp_finalized'] == true,
      mvpPlayerId: (row['mvp_player_id'] as num?)?.toInt(),
      mvpPlayerName: row['mvp_player_name']?.toString(),
      teamSizeLabel: row['team_size_label']?.toString() ?? '8v8',
      formationId: row['formation_id']?.toString() ?? '',
      formationName: row['formation_name']?.toString() ?? '',
      teamASlots: teamASlots,
      teamBSlots: teamBSlots,
      scoreA: (row['score_a'] as num?)?.toInt() ?? 0,
      scoreB: (row['score_b'] as num?)?.toInt() ?? 0,
      isCompleted: row['is_completed'] == true,
      liveStatus: matchLiveStatusFromDb(
        row['live_status']?.toString(),
        isCompleted: row['is_completed'] == true,
      ),
      liveStartedAt:
          DateTime.tryParse(row['live_started_at']?.toString() ?? '')?.toLocal(),
      liveElapsedSeconds:
          (row['live_elapsed_seconds'] as num?)?.toInt() ?? 0,
      goalsByPlayerId: goals,
      events: events,
      attendanceByPlayerId: attendance,
      balancePercent: (row['balance_percent'] as num?)?.toDouble() ?? 100,
      teamAColorValue:
          (row['team_a_color_value'] as num?)?.toInt() ?? 0xFF1565C0,
      teamBColorValue:
          (row['team_b_color_value'] as num?)?.toInt() ?? 0xFFC62828,
    );
  }
}
