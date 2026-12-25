import 'package:flutter/foundation.dart';

import '../models/attendance.dart';
import 'team_generator.dart';
import '../models/app_notification.dart';
import '../models/blocked_user.dart';
import '../models/match_event.dart';
import '../models/match_live_status.dart';
import '../models/match_record.dart';
import '../models/player.dart';
import '../models/player_invite.dart';
import '../models/position.dart';
import '../models/user_role.dart';
import 'storage_service.dart';
import 'supabase_repository.dart';

class AppController extends ChangeNotifier {
  final StorageService storage;
  final SupabaseRepository? remoteRepository;
  final bool communityLobbyOnly;
  bool _communityClosed = false;

  @override
  void notifyListeners() {
    if (!_communityClosed) super.notifyListeners();
  }

  void closeCommunity() {
    if (_communityClosed) return;
    _communityClosed = true;
    remoteRepository?.closeScope();
    players = [];
    matches = [];
    notifications = [];
    appUsers = [];
    myMvpVotes = {};
    appUser = null;
    selectedPlayerId = null;
    preferredPlayerId = null;
    super.dispose();
  }

  AppController(
    this.storage, {
    this.remoteRepository,
    this.communityLobbyOnly = false,
  });

  List<Player> players = [];
  List<Player> get footballPlayers => players.where((p) => p.footballEnabled).toList();
  List<MatchRecord> matches = [];
  bool darkMode = false;

  bool remoteConnected = false;
  String? syncError;

  AppUser? appUser;
  List<AppUser> appUsers = [];
  Map<String, int> myMvpVotes = {};
  List<AppNotification> notifications = [];
  int? selectedPlayerId;
  int? preferredPlayerId;
  bool identityChosenThisSession = false;

  int _nextPlayerId = 1;

  bool get cloudEnabled => remoteRepository != null;
  bool get isAuthenticated => appUser != null;
  UserRole? get currentRole => appUser?.role;
  bool get canManagePlayers {
    final role = appUser?.role;
    return !cloudEnabled || (role != null && role.canManagePlayers);
  }

  bool get canManageMatches {
    final role = appUser?.role;
    return !cloudEnabled || (role != null && role.canManageMatches);
  }

  bool get isAdmin => appUser?.role == UserRole.admin;
  int get unreadNotificationCount => notifications.where((item) => !item.isRead).length;
  String? get signedInEmail => appUser?.email ?? remoteRepository?.currentUserEmail;

  Player? get selectedPlayer {
    final id = selectedPlayerId;
    if (id == null) return null;
    for (final player in players) {
      if (player.id == id) return player;
    }
    return null;
  }

  bool initialCloudSyncComplete = false;
  bool initialCloudSyncInProgress = false;

  /// Loads the last known device state synchronously so the first frame does
  /// not wait for Supabase/network requests.
  void loadCachedState() {
    darkMode = storage.loadDarkMode();
    if (communityLobbyOnly) {
      initialCloudSyncComplete = true;
      return;
    }
    final localPlayers = storage.loadPlayers();
    final localMatches = storage.loadMatches()
      ..sort((a, b) => b.playedAt.compareTo(a.playedAt));

    players = localPlayers;
    matches = localMatches;
    darkMode = storage.loadDarkMode();
    preferredPlayerId = storage.loadLastSelectedPlayerId();

    initialCloudSyncComplete = remoteRepository == null;
    _recalculateLocalId();
    _validateCurrentIdentity();
  }

  /// Backwards-compatible full load. Normal app startup uses
  /// [loadCachedState] followed by [syncInitialRemote] in the background.
  Future<void> load() async {
    loadCachedState();
    await syncInitialRemote();
  }

  /// Performs the first cloud synchronization after the UI is already visible.
  /// Independent Supabase reads are started together to avoid serial network
  /// latency.
  Future<void> syncInitialRemote() async {
    final repository = remoteRepository;
    if (repository == null || communityLobbyOnly || _communityClosed) {
      initialCloudSyncComplete = true;
      notifyListeners();
      return;
    }
    if (initialCloudSyncInProgress) return;

    initialCloudSyncInProgress = true;
    final localPlayers = List<Player>.from(players);

    try {
      final remoteAppUser = await repository.fetchCurrentAppUser();
      if (_communityClosed) return;
      if (repository.communityId != null && remoteAppUser == null) {
        appUser = null;
        appUsers = [];
        players = [];
        matches = [];
        notifications = [];
        myMvpVotes = {};
        throw StateError('Topluluk üyeliği doğrulanamadı.');
      }
      final data = await Future.wait<Object>([
        repository.fetchPlayers(),
        repository.fetchMatches(),
        repository.hasAuthenticatedUser
            ? repository.fetchMyMvpVotes()
            : Future<Map<String, int>>.value(const {}),
        repository.hasAuthenticatedUser
            ? repository.fetchNotifications()
            : Future<List<AppNotification>>.value(const []),
      ]);
      if (_communityClosed) return;
      final remotePlayers = data[0] as List<Player>;
      final remoteMatches = data[1] as List<MatchRecord>;
      final remoteMvpVotes = data[2] as Map<String, int>;
      final remoteNotifications = data[3] as List<AppNotification>;

      // Never infer permission to restore local data from an empty RLS result.
      // Cloud restoration must be a separate, explicit administrative action.
      players = _mergeAvailability(remotePlayers, localPlayers);
      matches = remoteMatches
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
      appUser = remoteAppUser;
      myMvpVotes = remoteMvpVotes;
      notifications = remoteNotifications;
      selectedPlayerId = appUser?.playerId;
      identityChosenThisSession = appUser != null;
      remoteConnected = true;
      syncError = null;

      // Admin users are the only ones who need the account list. This is a
      // secondary request and no longer blocks the first application frame.
      appUsers = appUser?.role == UserRole.admin
          ? await repository.fetchAppUsers()
          : [];
      if (_communityClosed) return;
      await _restartNotificationSubscription();
      if (_communityClosed) return;

      await Future.wait([
        storage.savePlayers(players),
        storage.saveMatches(matches),
      ]);
    } catch (error) {
      remoteConnected = false;
      syncError =
          'Bulut verileri alınamadı. Bu oturumda cihazdaki son kayıtlar gösteriliyor. (${_friendlyError(error)})';
    } finally {
      initialCloudSyncInProgress = false;
      initialCloudSyncComplete = true;
      if (!_communityClosed) {
        _recalculateLocalId();
        _validateCurrentIdentity();
        notifyListeners();
      }
    }
  }

  Future<void> refreshFromRemote() async {
    final repository = remoteRepository;
    if (repository == null || communityLobbyOnly || _communityClosed) return;

    final localPlayers = players;
    try {
      final remoteAppUser = await repository.fetchCurrentAppUser();
      if (_communityClosed) return;
      if (repository.communityId != null && remoteAppUser == null) {
        appUser = null;
        appUsers = [];
        players = [];
        matches = [];
        notifications = [];
        myMvpVotes = {};
        throw StateError('Topluluk üyeliği doğrulanamadı.');
      }
      final data = await Future.wait<Object>([
        repository.fetchPlayers(),
        repository.fetchMatches(),
        repository.hasAuthenticatedUser
            ? repository.fetchMyMvpVotes()
            : Future<Map<String, int>>.value(const {}),
        repository.hasAuthenticatedUser
            ? repository.fetchNotifications()
            : Future<List<AppNotification>>.value(const []),
      ]);
      if (_communityClosed) return;
      final remotePlayers = data[0] as List<Player>;
      final remoteMatches = data[1] as List<MatchRecord>;
      final remoteMvpVotes = data[2] as Map<String, int>;
      final remoteNotifications = data[3] as List<AppNotification>;

      players = _mergeAvailability(remotePlayers, localPlayers);
      matches = remoteMatches
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
      appUser = remoteAppUser;
      myMvpVotes = remoteMvpVotes;
      notifications = remoteNotifications;
      appUsers = appUser?.role == UserRole.admin
          ? await repository.fetchAppUsers()
          : [];
      if (_communityClosed) return;
      await _restartNotificationSubscription();
      if (_communityClosed) return;
      selectedPlayerId = appUser?.playerId;
      remoteConnected = true;
      syncError = null;
      _validateCurrentIdentity();
      _recalculateLocalId();
      await Future.wait([
        storage.savePlayers(players),
        storage.saveMatches(matches),
      ]);
      notifyListeners();
    } catch (error) {
      remoteConnected = false;
      syncError = 'Supabase yenilemesi başarısız: ${_friendlyError(error)}';
      notifyListeners();
      rethrow;
    }
  }

  List<Player> _mergeAvailability(
    List<Player> remotePlayers,
    List<Player> cachedPlayers,
  ) {
    final availabilityById = {
      for (final player in cachedPlayers) player.id: player.isAvailableThisWeek,
    };
    return remotePlayers
        .map(
          (player) => player.copyWith(
            isAvailableThisWeek: player.footballEnabled && (availabilityById[player.id] ?? false),
          ),
        )
        .toList();
  }

  void _recalculateLocalId() {
    _nextPlayerId = players.isEmpty
        ? 1
        : players.map((player) => player.id).reduce((a, b) => a > b ? a : b) +
            1;
  }

  void _validatePreferredPlayer() {
    final preferred = preferredPlayerId;
    if (preferred != null && !players.any((player) => player.id == preferred)) {
      preferredPlayerId = null;
      storage.clearLastSelectedPlayerId();
    }
  }

  void _validateCurrentIdentity() {
    final selected = selectedPlayerId;
    if (selected != null && !players.any((player) => player.id == selected)) {
      selectedPlayerId = null;
    }
    _validatePreferredPlayer();
  }

  Future<bool> registerWithPassword({
    required String email,
    required String password,
  }) async {
    final repository = remoteRepository;
    if (repository == null) {
      throw StateError('Supabase yapılandırılmamış.');
    }

    final response = await repository.signUpWithPassword(
      email: email,
      password: password,
    );

    // Hosted Supabase projects enable email confirmation by default. When
    // confirmation is disabled, signUp returns a session immediately and the
    // user can continue without any e-mail dependency. If confirmation is
    // enabled, the account can be created but there is no session yet.
    if (response.session == null) return false;

    await _syncAuthenticatedIdentity();
    return true;
  }

  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final repository = remoteRepository;
    if (repository == null) {
      throw StateError('Supabase yapılandırılmamış.');
    }

    await repository.signInWithPassword(
      email: email,
      password: password,
    );
    await _syncAuthenticatedIdentity();
  }

  Future<void> _syncAuthenticatedIdentity() async {
    final repository = remoteRepository;
    if (repository == null || !repository.hasAuthenticatedUser) {
      throw StateError('Oturum açılamadı.');
    }

    if (communityLobbyOnly) {
      // The Auth event opens the lobby. Roles and player IDs are only
      // established after selecting a community, never from global app_users.
      identityChosenThisSession = true;
      notifyListeners();
      return;
    }
    appUser = await repository.fetchCurrentAppUser();
    if (appUser == null) {
      // The database trigger that creates app_users runs in the same auth
      // transaction. A null row here normally means the v2.8 migration has
      // not been applied or RLS is misconfigured.
      throw StateError(
        'Kullanıcı hesabı açıldı fakat uygulama profili bulunamadı. '
        'Supabase v2.8 migration ve RLS ayarlarını kontrol et.',
      );
    }

    selectedPlayerId = appUser?.playerId;
    preferredPlayerId = selectedPlayerId;
    identityChosenThisSession = true;
    appUsers = appUser?.role == UserRole.admin
        ? await repository.fetchAppUsers()
        : [];

    if (selectedPlayerId != null) {
      await storage.saveLastSelectedPlayerId(selectedPlayerId!);
    }

    await refreshFromRemote();
  }

  Future<void> deleteMyAccount() async {
    final repository = remoteRepository;
    if (repository == null || !repository.hasAuthenticatedUser) {
      throw StateError('Silinecek aktif hesap bulunamadı.');
    }
    await repository.deleteCurrentAccount();
    // The server removes the Auth user; clear the local Supabase session too
    // so the deleted JWT is never reused by this device.
    try {
      await repository.signOut();
    } catch (_) {
      // The user may already be gone server-side; local app state is still cleared.
    }
    appUser = null;
    appUsers = [];
    myMvpVotes = {};
    notifications = [];
    selectedPlayerId = null;
    preferredPlayerId = null;
    identityChosenThisSession = true;
    await storage.clearPrivateSessionState();
    notifyListeners();
  }

  bool get ugcTermsAccepted => storage.loadUgcTermsAccepted();

  Future<void> acceptUgcTerms() => storage.saveUgcTermsAccepted(true);

  Future<void> reportGoalVideo({
    required MatchRecord match,
    required MatchEvent event,
    required String reason,
  }) async {
    final path = event.videoPath;
    final repository = remoteRepository;
    if (repository == null || path == null || path.isEmpty) {
      throw StateError('Bildirilecek video bulunamadı.');
    }
    await repository.reportGoalVideo(
      matchId: match.id,
      eventId: event.clientEventId,
      videoPath: path,
      reason: reason,
    );
  }

  Future<String> blockGoalVideoUploader(MatchEvent event) async {
    final path = event.videoPath;
    final repository = remoteRepository;
    if (repository == null || path == null || path.isEmpty) {
      throw StateError('Engellenecek video bulunamadı.');
    }
    return repository.blockGoalVideoUploader(path);
  }

  Future<List<BlockedUser>> fetchBlockedUsers() async {
    final repository = remoteRepository;
    if (repository == null) return const [];
    return repository.fetchBlockedUsers();
  }

  Future<void> unblockUser(String userId) async {
    final repository = remoteRepository;
    if (repository == null) return;
    await repository.unblockUser(userId);
  }

  Future<void> signOut() async {
    final repository = remoteRepository;
    if (repository != null) {
      await repository.unsubscribeNotifications();
      await repository.signOut();
    }
    appUser = null;
    appUsers = [];
    myMvpVotes = {};
    notifications = [];
    selectedPlayerId = null;
    identityChosenThisSession = false;
    notifyListeners();
  }

  void chooseGuest() {
    selectedPlayerId = null;
    identityChosenThisSession = true;
    notifyListeners();
  }

  void prepareIdentityChoice() {
    identityChosenThisSession = false;
    notifyListeners();
  }

  bool hasPlayerNamed(String name, {int? exceptId}) => footballPlayers.any(
        (player) =>
            player.id != exceptId &&
            player.name.trim().toLowerCase() == name.trim().toLowerCase(),
      );

  Future<Player> addPlayer({
    required String name,
    required Position position,
    required double rating,
    bool available = false,
    List<Position> additionalPositions = const [],
  }) async {
    if (cloudEnabled && !canManagePlayers) {
      throw StateError('Oyuncu eklemek için organizatör yetkisi gerekli.');
    }
    try {
      final repository = remoteRepository;
      final Player player;
      if (repository != null) {
        final saved = await repository.addPlayer(
          name: name,
          position: position,
          additionalPositions: additionalPositions,
          rating: rating,
        );
        player = saved.copyWith(isAvailableThisWeek: available);
        remoteConnected = true;
      } else {
        Player? existing;
        for (final p in players) {
          if (!p.footballEnabled && p.name.trim().toLowerCase() == name.trim().toLowerCase()) { existing = p; break; }
        }
        player = Player(
          id: existing?.id ?? _nextPlayerId++,
          authUserId: existing?.authUserId,
          name: name.trim(),
          position: position,
          additionalPositions: additionalPositions,
          rating: rating,
          isAvailableThisWeek: available,
        );
      }

      players = [...players.where((p) => p.id != player.id), player];
      players.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      await storage.savePlayers(players);
      syncError = null;
      notifyListeners();
      return player;
    } catch (error) {
      _recordWriteError('Oyuncu eklenemedi', error);
      rethrow;
    }
  }

  Future<void> updatePlayer(Player updated) async {
    if (cloudEnabled && !canManagePlayers) {
      throw StateError('Oyuncu düzenlemek için organizatör yetkisi gerekli.');
    }
    try {
      var saved = updated;
      final repository = remoteRepository;
      if (repository != null) {
        final remote = await repository.updatePlayer(updated);
        saved = remote.copyWith(
          isAvailableThisWeek: updated.isAvailableThisWeek,
        );
        remoteConnected = true;
      }

      players = players
          .map((player) => player.id == saved.id ? saved : player)
          .toList();
      await storage.savePlayers(players);
      syncError = null;
      notifyListeners();
    } catch (error) {
      _recordWriteError('Oyuncu güncellenemedi', error);
      rethrow;
    }
  }

  Future<void> removePlayer(int id) async {
    if (cloudEnabled && !canManagePlayers) {
      throw StateError('Oyuncu silmek için organizatör yetkisi gerekli.');
    }
    try {
      final repository = remoteRepository;
      if (repository != null) {
        await repository.deletePlayer(id);
        remoteConnected = true;
      }

      players = players.map((p) => p.id == id ? p.copyWith(footballEnabled: false, isAvailableThisWeek: false) : p).toList();
      await storage.savePlayers(players);
      syncError = null;
      notifyListeners();
    } catch (error) {
      _recordWriteError('Oyuncu silinemedi', error);
      rethrow;
    }
  }

  Future<void> setAvailability(int id, bool available) async {
    players = players
        .map(
          (player) => player.id == id
              ? player.copyWith(isAvailableThisWeek: available)
              : player,
        )
        .toList();
    await storage.savePlayers(players);
    notifyListeners();
  }

  Future<void> clearAvailability() async {
    players = players
        .map((player) => player.copyWith(isAvailableThisWeek: false))
        .toList();
    await storage.savePlayers(players);
    notifyListeners();
  }

  Future<void> trimAvailability(int maxSelected) async {
    int kept = 0;
    players = players.map((player) {
      if (!player.footballEnabled || !player.isAvailableThisWeek) return player;
      kept++;
      return kept <= maxSelected
          ? player
          : player.copyWith(isAvailableThisWeek: false);
    }).toList();
    await storage.savePlayers(players);
    notifyListeners();
  }

  Future<void> _restartNotificationSubscription() async {
    final repository = remoteRepository;
    if (repository == null || _communityClosed) return;
    await repository.subscribeNotifications((notification) {
      if (_communityClosed) return;
      if (notifications.any((item) => item.id == notification.id)) return;
      notifications = [notification, ...notifications]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      notifyListeners();
    });
  }

  Future<void> markNotificationRead(AppNotification notification) async {
    if (notification.isRead) return;
    final repository = remoteRepository;
    if (repository != null) {
      await repository.markNotificationRead(notification.id);
    }
    final now = DateTime.now();
    notifications = notifications
        .map((item) => item.id == notification.id ? item.copyWith(readAt: now) : item)
        .toList();
    notifyListeners();
  }

  Future<void> markAllNotificationsRead() async {
    final repository = remoteRepository;
    if (repository != null) {
      await repository.markAllNotificationsRead();
    }
    final now = DateTime.now();
    notifications = notifications
        .map((item) => item.isRead ? item : item.copyWith(readAt: now))
        .toList();
    notifyListeners();
  }

  Future<int> sendAttendanceReminder(MatchRecord match) async {
    if (!canManageMatches) {
      throw StateError('Katılım hatırlatmasını yalnızca Organizatör/Admin gönderebilir.');
    }
    final repository = remoteRepository;
    if (repository == null) return 0;
    return repository.sendAttendanceReminder(match.id);
  }

  Future<void> saveMatch(MatchRecord match) async {
    if (cloudEnabled && !canManageMatches) {
      throw StateError('Maç kaydetmek için organizatör yetkisi gerekli.');
    }
    try {
      final repository = remoteRepository;
      if (repository != null) {
        await repository.saveMatch(match);
        remoteConnected = true;
      }
      matches = [match, ...matches];
      await storage.saveMatches(matches);
      syncError = null;
      notifyListeners();
    } catch (error) {
      _recordWriteError('Maç kaydedilemedi', error);
      rethrow;
    }
  }

  Future<void> replaceDraftMatch(MatchRecord match) async {
    if (cloudEnabled && !canManageMatches) {
      throw StateError('Maç kadrosunu güncellemek için organizatör yetkisi gerekli.');
    }
    try {
      final repository = remoteRepository;
      if (repository != null) {
        await repository.replaceDraftMatch(match);
        remoteConnected = true;
      }
      matches = matches
          .map((item) => item.id == match.id
              ? match.copyWith(createdAt: item.createdAt, attendanceByPlayerId: item.attendanceByPlayerId)
              : item)
          .toList()
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
      await storage.saveMatches(matches);
      syncError = null;
      notifyListeners();
    } catch (error) {
      _recordWriteError('Maç kadrosu güncellenemedi', error);
      rethrow;
    }
  }

  Future<void> replacePlannedPlayer(String matchId, int outgoing, int incoming) async {
    if (!canManageMatches) throw StateError('Organizatör yetkisi gerekli.');
    final match = matches.firstWhere((m) => m.id == matchId);
    final player = footballPlayers.firstWhere((p) => p.id == incoming);
    final updated = replacePlannedFootballPlayer(match, outgoing, player,
        balancingRatings: {for (final p in [...match.allPlayers, player]) p.id: players.any((current) => current.id == p.id) ? effectiveRatingForPlayer(p.id) : p.rating});
    final repository = remoteRepository;
    if (repository != null) {
      await repository.replacePlannedPlayer(match, outgoing, incoming, updated.balancePercent);
      _mergeRefreshedMatch(matchId, await repository.fetchMatches(matchId: matchId));
    } else {
      matches = matches.map((m) => m.id == matchId ? updated : m).toList();
    }
    await storage.saveMatches(matches);
    notifyListeners();
  }

  Future<void> savePlannedLayout(MatchRecord before, TeamResult result) async {
    if (!canManageMatches) throw StateError('Organizatör yetkisi gerekli.');
    final current = matches.firstWhere((m) => m.id == before.id);
    if (!canRearrangeFootballMatch(current) ||
        !sameFootballLayout(current, before)) {
      throw StateError('Maç değişmiş veya başlamış. Lütfen yenileyin.');
    }
    final updated = current.copyWith(teamASlots: result.teamASlots,
        teamBSlots: result.teamBSlots, balancePercent: result.balancePercent);
    if (!validFootballLayoutChange(current, updated)) {
      throw StateError('Takımlar arasında yalnızca aynı mevkiler değiştirilebilir.');
    }
    final repository = remoteRepository;
    if (repository != null) {
      await repository.savePlannedLayout(before, updated);
      _mergeRefreshedMatch(before.id, await repository.fetchMatches(matchId: before.id));
    } else {
      matches = matches.map((m) => m.id == before.id ? updated : m).toList();
    }
    await storage.saveMatches(matches);
    notifyListeners();
  }

  Future<void> renameMatch(String id, String title) async {
    if (!canManageMatches) throw StateError('Organizatör yetkisi gerekli.');
    final clean = title.trim();
    if (clean.isEmpty || clean.length > 120) throw ArgumentError('Maç adı 1–120 karakter olmalı.');
    final repository = remoteRepository;
    if (repository != null) {
      await repository.renameMatch(id, clean);
      _mergeRefreshedMatch(id, await repository.fetchMatches(matchId: id));
    } else {
      matches = matches.map((m) => m.id == id ? m.copyWith(title: clean) : m).toList();
    }
    await storage.saveMatches(matches);
    notifyListeners();
  }

  Future<void> swapCompletedPlayers(String matchId, int first, int second) async {
    final repository = remoteRepository;
    if (!canManageMatches || repository == null) throw StateError('Bulut bağlantısı ve organizatör yetkisi gerekli.');
    await repository.swapCompletedPlayers(matchId, first, second);
    await refreshFromRemote();
  }

  void _mergeRefreshedMatch(String matchId, List<MatchRecord> refreshed) {
    if (refreshed.length != 1 || refreshed.single.id != matchId) {
      throw StateError('Güncellenen maç sunucudan doğrulanamadı. Yenilemeyi deneyin.');
    }
    matches = [
      ...matches.where((item) => item.id != matchId),
      refreshed.single,
    ]..sort((a, b) => b.playedAt.compareTo(a.playedAt));
  }

  Future<void> updateMatchResult(MatchRecord match) async {
    if (cloudEnabled && !canManageMatches) {
      throw StateError('Maç sonucu girmek için organizatör yetkisi gerekli.');
    }
    try {
      final repository = remoteRepository;
      if (repository != null) {
        await repository.updateMatchResult(match);
        final refreshed = await repository.fetchMatches(matchId: match.id);
        _mergeRefreshedMatch(match.id, refreshed);
        await storage.saveMatches(matches);
        remoteConnected = true;
        syncError = null;
        notifyListeners();
        return;
      }
      matches = matches
          .map((item) => item.id == match.id ? match : item)
          .toList()
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
      await storage.saveMatches(matches);
      syncError = null;
      notifyListeners();
    } catch (error) {
      _recordWriteError('Maç sonucu güncellenemedi', error);
      rethrow;
    }
  }

  Future<MatchRecord> changeLiveMatchState(
    MatchRecord match,
    LiveMatchAction action,
  ) async {
    if (cloudEnabled && !canManageMatches) {
      throw StateError('Canlı maçı yalnızca Organizatör/Admin yönetebilir.');
    }
    if (!match.hasLineup) {
      throw StateError('Canlı maç başlatmak için önce kadro oluşturulmalı.');
    }

    try {
      var updated = match;
      final repository = remoteRepository;
      if (repository != null) {
        updated = await repository.setLiveMatchState(match, action);
        if (action == LiveMatchAction.finish) {
          final refreshed = await repository.fetchMatches(matchId: match.id);
          updated = refreshed.firstWhere((m) => m.id == match.id, orElse: () => updated);
        }
        remoteConnected = true;
      } else {
        final now = DateTime.now();
        switch (action) {
          case LiveMatchAction.start:
          case LiveMatchAction.resume:
            updated = match.copyWith(
              liveStatus: MatchLiveStatus.live,
              liveStartedAt: now,
            );
            break;
          case LiveMatchAction.pause:
            updated = match.copyWith(
              liveStatus: MatchLiveStatus.paused,
              liveElapsedSeconds: match.elapsedSecondsAt(now),
              clearLiveStartedAt: true,
            );
            break;
          case LiveMatchAction.finish:
            updated = match.copyWith(
              isCompleted: true,
              liveStatus: MatchLiveStatus.completed,
              liveElapsedSeconds: match.elapsedSecondsAt(now),
              clearLiveStartedAt: true,
            );
            break;
        }
      }

      matches = matches
          .map((item) => item.id == match.id ? updated : item)
          .toList()
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
      await storage.saveMatches(matches);
      syncError = null;
      notifyListeners();
      return updated;
    } catch (error) {
      _recordWriteError('Canlı maç durumu güncellenemedi', error);
      rethrow;
    }
  }

  Future<void> saveLiveMatchProgress(MatchRecord match) async {
    if (cloudEnabled && !canManageMatches) {
      throw StateError('Canlı maç olaylarını yalnızca Organizatör/Admin yönetebilir.');
    }
    try {
      final repository = remoteRepository;
      if (repository != null) {
        await repository.saveLiveMatchProgress(match);
        remoteConnected = true;
      }
      matches = matches
          .map((item) => item.id == match.id ? match : item)
          .toList()
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
      await storage.saveMatches(matches);
      syncError = null;
      notifyListeners();
    } catch (error) {
      _recordWriteError('Canlı maç kaydedilemedi', error);
      rethrow;
    }
  }

  Future<MatchRecord> finishLiveMatch(MatchRecord match) async {
    await saveLiveMatchProgress(match);
    return changeLiveMatchState(match, LiveMatchAction.finish);
  }

  Future<void> setAttendance(
    MatchRecord match,
    AttendanceStatus? status, {
    int? playerId,
  }) async {
    match = matches.firstWhere((m) => m.id == match.id);
    if (!canManageMatches && (match.isCompleted || match.isLive || match.isLivePaused)) {
      throw StateError('Başlamış veya tamamlanmış maçın katılımı değiştirilemez.');
    }
    final id = playerId ?? selectedPlayerId;
    if (id == null) throw StateError('Katılım için bir oyuncu profili gerekli.');
    if (!footballPlayers.any((p) => p.id == id) && !(canManageMatches && match.containsPlayer(id))) {
      throw StateError('Futbol oyuncu havuzuna kayıtlı olman gerekiyor.');
    }
    if (playerId != null && playerId != selectedPlayerId && !canManageMatches) {
      throw StateError('Başka bir oyuncunun katılımını yalnızca organizatör değiştirebilir.');
    }
    final repository = remoteRepository;
    if (repository != null) {
      await repository.setAttendance(matchId: match.id, playerId: id, status: status);
    }
    final latest = matches.firstWhere((m) => m.id == match.id);
    final attendance = Map<int, AttendanceStatus>.from(latest.attendanceByPlayerId);
    if (status == null) {
      attendance.remove(id);
    } else {
      attendance[id] = status;
    }
    final updated = latest.copyWith(attendanceByPlayerId: attendance);
    matches = matches.map((item) => item.id == match.id ? updated : item).toList();
    await storage.saveMatches(matches);
    notifyListeners();
  }

  Future<void> deleteMatch(String id) async {
    if (cloudEnabled && !canManageMatches) {
      throw StateError('Maç silmek için organizatör yetkisi gerekli.');
    }
    try {
      final repository = remoteRepository;
      if (repository != null) {
        await repository.deleteMatch(id);
        remoteConnected = true;
      }
      matches = matches.where((match) => match.id != id).toList();
      await storage.saveMatches(matches);
      syncError = null;
      notifyListeners();
    } catch (error) {
      _recordWriteError('Maç silinemedi', error);
      rethrow;
    }
  }

  Future<void> updateUserRole(String userId, UserRole role) async {
    if (!isAdmin) throw StateError('Bu işlem yalnızca Admin rolüne açıktır.');
    final repository = remoteRepository;
    if (repository == null) return;
    await repository.setUserRole(userId, role);
    appUsers = await repository.fetchAppUsers();
    if (appUser?.userId == userId) {
      appUser = await repository.fetchCurrentAppUser();
    }
    notifyListeners();
  }

  bool canVoteForMvp(MatchRecord match) {
    return remoteRepository?.hasAuthenticatedUser == true && match.mvpVotingOpen;
  }

  int? myMvpVoteForMatch(String matchId) => myMvpVotes[matchId];

  Future<void> castMvpVote(MatchRecord match, int playerId) async {
    if (!canVoteForMvp(match)) {
      throw StateError('MVP oylaması açık olmalı ve giriş yapmalısın.');
    }
    if (playerId == appUser?.playerId) {
      throw StateError('Kendine MVP oyu veremezsin.');
    }
    if (!match.containsPlayer(playerId)) {
      throw StateError('MVP yalnızca maçta oynayan bir oyuncuya verilebilir.');
    }
    final repository = remoteRepository;
    if (repository == null) {
      throw StateError('MVP oylaması için bulut bağlantısı gerekli.');
    }

    try {
      await repository.castMvpVote(matchId: match.id, playerId: playerId);
      myMvpVotes = {...myMvpVotes, match.id: playerId};
      final refreshedMatches = await repository.fetchMatches(matchId: match.id);
      _mergeRefreshedMatch(match.id, refreshedMatches);
      await storage.saveMatches(matches);
      remoteConnected = true;
      syncError = null;
      notifyListeners();
    } catch (error) {
      _recordWriteError('MVP oyu kaydedilemedi', error);
      rethrow;
    }
  }

  double formRatingForPlayer(int playerId) {
    Player? player;
    for (final item in players) {
      if (item.id == playerId) {
        player = item;
        break;
      }
    }
    if (player == null) return 0;

    final recent = matchesForPlayer(playerId)
        .where((match) => match.isCompleted)
        .take(5)
        .toList();
    if (recent.isEmpty) return player.rating;

    const weights = [1.35, 1.2, 1.08, 0.96, 0.86];
    double weighted = 0;
    double weightTotal = 0;

    for (var i = 0; i < recent.length; i++) {
      final value = performanceRatingForMatch(playerId, recent[i]);
      final weight = weights[i];
      weighted += value * weight;
      weightTotal += weight;
    }

    return (weighted / weightTotal).clamp(1.0, 5.0).toDouble();
  }

  double effectiveRatingForPlayer(int playerId) {
    Player? player;
    for (final item in players) {
      if (item.id == playerId) {
        player = item;
        break;
      }
    }
    if (player == null) return 0;
    final hasHistory = matches.any(
      (match) => match.isCompleted && match.containsPlayer(playerId),
    );
    if (!hasHistory) return player.rating;
    final form = formRatingForPlayer(playerId);
    return (player.rating * .70 + form * .30).clamp(.5, 5.0).toDouble();
  }

  Map<int, double> balancingRatingsFor(Iterable<Player> items) => {
        for (final player in items) player.id: effectiveRatingForPlayer(player.id),
      };

  Future<PlayerInvite> createPlayerInvite(int playerId) async {
    if (!canManagePlayers) {
      throw StateError('Davet oluşturmak için Organizatör veya Admin hesabı gerekli.');
    }
    final repository = remoteRepository;
    if (repository == null) throw StateError('Davet sistemi için bulut bağlantısı gerekli.');
    return repository.createPlayerInvite(playerId);
  }

  Future<void> redeemPlayerInvite(String code) async {
    final repository = remoteRepository;
    if (repository == null || !repository.hasAuthenticatedUser) {
      throw StateError('Davet kodunu kullanmak için önce giriş yapmalısın.');
    }
    try {
      appUser = await repository.redeemPlayerInvite(code);
      selectedPlayerId = appUser?.playerId;
      preferredPlayerId = selectedPlayerId;
      identityChosenThisSession = true;
      players = await repository.fetchPlayers();
      if (selectedPlayerId != null) {
        await storage.saveLastSelectedPlayerId(selectedPlayerId!);
      }
      remoteConnected = true;
      syncError = null;
      notifyListeners();
    } catch (error) {
      _recordWriteError('Davet kodu kullanılamadı', error);
      rethrow;
    }
  }

  Future<String> uploadGoalVideo({
    required MatchRecord match,
    required MatchEvent event,
    required Uint8List bytes,
    required String fileName,
    required int durationSeconds,
  }) async {
    if (durationSeconds < 1 || durationSeconds > 10) {
      throw ArgumentError('Gol videosu 1-10 saniye arasında olmalı.');
    }
    if (bytes.lengthInBytes > 25 * 1024 * 1024) {
      throw ArgumentError('Gol videosu en fazla 25 MB olabilir.');
    }
    final repository = remoteRepository;
    if (repository == null) throw StateError('Video yüklemek için bulut bağlantısı gerekli.');
    if (!event.type.supportsGoalVideo) {
      throw StateError('Video yalnızca gol veya penaltı golüne eklenebilir.');
    }
    if (event.clientEventId.isEmpty) {
      throw StateError('Bu olayın video kimliği oluşturulmamış.');
    }
    return repository.uploadGoalVideo(
      matchId: match.id,
      eventId: event.clientEventId,
      bytes: bytes,
      fileName: fileName,
      durationSeconds: durationSeconds,
    );
  }

  Future<MatchRecord> attachGoalVideo({
    required MatchRecord match,
    required MatchEvent event,
    required Uint8List bytes,
    required String fileName,
    required int durationSeconds,
  }) async {
    final eventId = event.clientEventId.isEmpty
        ? '${DateTime.now().microsecondsSinceEpoch}-${event.playerId}'
        : event.clientEventId;
    final normalized = event.copyWith(clientEventId: eventId);
    final path = await uploadGoalVideo(
      match: match,
      event: normalized,
      bytes: bytes,
      fileName: fileName,
      durationSeconds: durationSeconds,
    );
    final events = List<MatchEvent>.from(match.events);
    final index = events.indexWhere((item) => identical(item, event) ||
        (event.clientEventId.isNotEmpty &&
            item.clientEventId == event.clientEventId));
    if (index < 0) {
      await deleteGoalVideo(path);
      throw StateError('Video eklenecek maç olayı bulunamadı.');
    }
    events[index] = normalized.copyWith(
      videoPath: path,
      videoDurationSeconds: durationSeconds,
    );
    final updated = match.copyWith(events: events);
    try {
      if (updated.isCompleted) {
        await updateMatchResult(updated);
      } else {
        await saveLiveMatchProgress(updated);
      }
      return updated;
    } catch (_) {
      await deleteGoalVideo(path);
      rethrow;
    }
  }

  Future<void> deleteGoalVideo(String path) async {
    final repository = remoteRepository;
    if (repository == null) return;
    await repository.deleteGoalVideo(path);
  }

  Future<String> goalVideoSignedUrl(String path) async {
    final repository = remoteRepository;
    if (repository == null) throw StateError('Video için bulut bağlantısı gerekli.');
    return repository.createGoalVideoSignedUrl(path);
  }

  double performanceRatingForMatch(int playerId, MatchRecord match) {
    if (!match.isCompleted || !match.containsPlayer(playerId)) return 0;
    double performance = 3.0;
    if (match.playerWasWinner(playerId)) {
      performance += .42;
    } else if (match.playerWasLoser(playerId)) {
      performance -= .22;
    } else {
      performance += .08;
    }
    performance += match.goalsForPlayer(playerId).clamp(0, 3).toDouble() * .30;
    performance += match.assistsForPlayer(playerId).clamp(0, 3).toDouble() * .20;
    performance -= match.cardsForPlayer(playerId, MatchEventType.yellowCard) * .10;
    performance -= match.cardsForPlayer(playerId, MatchEventType.redCard) * .38;
    performance -= match.ownGoalsForPlayer(playerId) * .28;
    performance -=
        match.cardsForPlayer(playerId, MatchEventType.penaltyMissed) * .18;
    performance +=
        match.cardsForPlayer(playerId, MatchEventType.penaltySaved) * .25;
    if (match.playerWasMvp(playerId)) performance += .48;
    return performance.clamp(1.0, 5.0).toDouble();
  }

  int currentWinStreakForPlayer(int playerId) {
    var streak = 0;
    for (final match in matchesForPlayer(playerId).where((m) => m.isCompleted)) {
      if (!match.playerWasWinner(playerId)) break;
      streak++;
    }
    return streak;
  }

  MatchRecord? bestPerformanceMatchForPlayer(int playerId) {
    final completed = matchesForPlayer(playerId)
        .where((match) => match.isCompleted)
        .toList();
    if (completed.isEmpty) return null;
    completed.sort((a, b) => performanceRatingForMatch(playerId, b)
        .compareTo(performanceRatingForMatch(playerId, a)));
    return completed.first;
  }

  Future<void> setDarkMode(bool enabled) async {
    darkMode = enabled;
    await storage.saveDarkMode(enabled);
    notifyListeners();
  }

  List<PlayerStatistics> statistics() {
    final result = <PlayerStatistics>[];
    for (final player in footballPlayers) {
      int played = 0;
      int wins = 0;
      int draws = 0;
      int losses = 0;
      int goals = 0;
      int assists = 0;
      int yellows = 0;
      int reds = 0;
      int penaltyGoals = 0;
      int ownGoals = 0;
      int penaltyMisses = 0;
      int penaltySaves = 0;
      int injuries = 0;
      int mvpAwards = 0;

      for (final match in matches) {
        if (!match.isCompleted || !match.containsPlayer(player.id)) continue;
        played++;
        goals += match.goalsForPlayer(player.id);
        assists += match.assistsForPlayer(player.id);
        yellows += match.cardsForPlayer(player.id, MatchEventType.yellowCard);
        reds += match.cardsForPlayer(player.id, MatchEventType.redCard);
        penaltyGoals += match.penaltyGoalsForPlayer(player.id);
        ownGoals += match.ownGoalsForPlayer(player.id);
        penaltyMisses += match.cardsForPlayer(player.id, MatchEventType.penaltyMissed);
        penaltySaves += match.cardsForPlayer(player.id, MatchEventType.penaltySaved);
        injuries += match.cardsForPlayer(player.id, MatchEventType.injury);
        if (match.playerWasMvp(player.id)) mvpAwards++;
        if (match.scoreA == match.scoreB) {
          draws++;
        } else if (match.playerWasWinner(player.id)) {
          wins++;
        } else if (match.playerWasLoser(player.id)) {
          losses++;
        }
      }

      result.add(
        PlayerStatistics(
          player: player,
          matches: played,
          wins: wins,
          draws: draws,
          losses: losses,
          goals: goals,
          assists: assists,
          yellowCards: yellows,
          redCards: reds,
          penaltyGoals: penaltyGoals,
          ownGoals: ownGoals,
          penaltyMisses: penaltyMisses,
          penaltySaves: penaltySaves,
          injuries: injuries,
          mvpAwards: mvpAwards,
          formRating: formRatingForPlayer(player.id),
          effectiveRating: effectiveRatingForPlayer(player.id),
        ),
      );
    }

    result.sort((a, b) {
      final winCompare = b.wins.compareTo(a.wins);
      if (winCompare != 0) return winCompare;
      final contributionCompare = b.goalContributions.compareTo(a.goalContributions);
      if (contributionCompare != 0) return contributionCompare;
      return b.matches.compareTo(a.matches);
    });
    return result;
  }

  PlayerStatistics? statisticsForPlayer(int playerId) {
    for (final stat in statistics()) {
      if (stat.player.id == playerId) return stat;
    }
    return null;
  }

  List<MatchRecord> matchesForPlayer(int playerId) => matches
      .where((match) => match.containsPlayer(playerId))
      .toList()
    ..sort((a, b) => b.playedAt.compareTo(a.playedAt));

  void _recordWriteError(String prefix, Object error) {
    remoteConnected = false;
    syncError = '$prefix: ${_friendlyError(error)}';
    notifyListeners();
  }

  String _friendlyError(Object error) {
    final raw = error.toString().replaceFirst('Exception: ', '');
    if (raw.length <= 180) return raw;
    return '${raw.substring(0, 177)}...';
  }
}
