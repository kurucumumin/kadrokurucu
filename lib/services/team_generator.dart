import 'dart:math';

import '../models/formation.dart';
import '../models/player.dart';
import '../models/position.dart';

enum TeamSide { a, b }

class TeamResult {
  final Formation formation;
  final Map<String, Player> teamASlots;
  final Map<String, Player> teamBSlots;
  final Map<int, double> balancingRatings;

  const TeamResult({
    required this.formation,
    required this.teamASlots,
    required this.teamBSlots,
    this.balancingRatings = const {},
  });

  List<Player> get teamA => teamASlots.values.toList();
  List<Player> get teamB => teamBSlots.values.toList();

  double _rating(Player player) => balancingRatings[player.id] ?? player.rating;

  double get teamARating =>
      teamASlots.values.fold(0.0, (sum, player) => sum + _rating(player));
  double get teamBRating =>
      teamBSlots.values.fold(0.0, (sum, player) => sum + _rating(player));
  double get ratingDifference => (teamARating - teamBRating).abs();

  Map<String, Player> slotsFor(TeamSide side) =>
      side == TeamSide.a ? teamASlots : teamBSlots;

  double roleAverage(TeamSide side, TacticalRole role) {
    final slots = formation.slots
        .where((slot) => slot.role == role)
        .map((slot) => slotsFor(side)[slot.id])
        .whereType<Player>()
        .toList();
    if (slots.isEmpty) return 0;
    return slots.fold(0.0, (sum, player) => sum + _rating(player)) / slots.length;
  }

  double roleBalancePercent(TacticalRole role) {
    final a = roleAverage(TeamSide.a, role);
    final b = roleAverage(TeamSide.b, role);
    if (a == 0 && b == 0) return 100;
    final base = max(a, b);
    return (100 - (((a - b).abs() / base) * 100)).clamp(0, 100).toDouble();
  }

  double get balancePercent {
    final maxRating = max(teamARating, teamBRating);
    final totalBalance = maxRating == 0
        ? 100.0
        : (100 - (ratingDifference / maxRating * 100)).clamp(0, 100).toDouble();

    final activeRoles = TacticalRole.values
        .where((role) => formation.countForRole(role) > 0)
        .toList();
    final roleBalance = activeRoles.isEmpty
        ? 100.0
        : activeRoles
                .map(roleBalancePercent)
                .fold(0.0, (sum, value) => sum + value) /
            activeRoles.length;

    return (totalBalance * .58 + roleBalance * .42).clamp(0, 100).toDouble();
  }

  TeamResult swapWithinTeam(TeamSide side, String firstSlotId, String secondSlotId) {
    if (firstSlotId == secondSlotId) return this;
    final source = slotsFor(side);
    final firstPlayer = source[firstSlotId];
    final secondPlayer = source[secondSlotId];
    if (firstPlayer == null || secondPlayer == null) return this;

    final updatedSlots = Map<String, Player>.from(source)
      ..[firstSlotId] = secondPlayer
      ..[secondSlotId] = firstPlayer;

    return TeamResult(
      formation: formation,
      teamASlots: side == TeamSide.a ? updatedSlots : teamASlots,
      teamBSlots: side == TeamSide.b ? updatedSlots : teamBSlots,
      balancingRatings: balancingRatings,
    );
  }
}

class TeamGenerator {
  TeamResult generateTeams(
    List<Player> availablePlayers, {
    required Formation formation,
    int variationSeed = 0,
    Map<int, double> balancingRatings = const {},
  }) {
    final requiredTotal = formation.teamSize.totalPlayers;
    if (availablePlayers.length != requiredTotal) {
      throw Exception(
        '${formation.teamSize.label} için tam $requiredTotal oyuncu seçmelisin. '
        'Şu an ${availablePlayers.length} oyuncu seçili.',
      );
    }

    final playersByRole = <TacticalRole, List<Player>>{
      for (final role in TacticalRole.values) role: <Player>[],
    };
    for (final player in availablePlayers) {
      playersByRole[tacticalRoleForPosition(player.position)]!.add(player);
    }

    final roleErrors = <String>[];
    for (final role in TacticalRole.values) {
      final requiredForBothTeams = formation.countForRole(role) * 2;
      final actual = playersByRole[role]!.length;
      if (actual != requiredForBothTeams) {
        roleErrors.add('${tacticalRoleToText(role)}: $actual/$requiredForBothTeams');
      }
    }
    if (roleErrors.isNotEmpty) {
      throw Exception(
        '${formation.teamSize.label} - ${formation.name} dizilişi için oyuncu dağılımı uygun değil.\n'
        '${roleErrors.join(' | ')}',
      );
    }

    final candidates = <_Candidate>[];
    final candidateCount = variationSeed == 0 ? 72 : 96;
    for (int candidateIndex = 0; candidateIndex < candidateCount; candidateIndex++) {
      final random = Random(
        7919 + variationSeed * 104729 + candidateIndex * 1543,
      );
      final aByRole = <TacticalRole, List<Player>>{
        for (final role in TacticalRole.values) role: <Player>[],
      };
      final bByRole = <TacticalRole, List<Player>>{
        for (final role in TacticalRole.values) role: <Player>[],
      };

      for (final role in TacticalRole.values) {
        final shuffled = [...playersByRole[role]!]..shuffle(random);
        final half = shuffled.length ~/ 2;
        aByRole[role]!.addAll(shuffled.take(half));
        bByRole[role]!.addAll(shuffled.skip(half));
      }

      candidates.add(
        _Candidate(
          aByRole,
          bByRole,
          _candidateScore(aByRole, bByRole, balancingRatings),
        ),
      );
    }

    candidates.sort((a, b) => a.score.compareTo(b.score));
    final poolSize = min(8, candidates.length);
    final pickIndex = variationSeed == 0 ? 0 : variationSeed % poolSize;
    final selected = candidates[pickIndex];

    final teamASlots = _assignPlayersToSlots(
      formation: formation,
      playersByRole: selected.teamAByRole,
      balancingRatings: balancingRatings,
    );
    final teamBSlots = _assignPlayersToSlots(
      formation: formation,
      playersByRole: selected.teamBByRole,
      balancingRatings: balancingRatings,
    );

    return TeamResult(
      formation: formation,
      teamASlots: teamASlots,
      teamBSlots: teamBSlots,
      balancingRatings: balancingRatings,
    );
  }

  double _candidateScore(
    Map<TacticalRole, List<Player>> teamA,
    Map<TacticalRole, List<Player>> teamB,
    Map<int, double> balancingRatings,
  ) {
    double totalA = 0;
    double totalB = 0;
    double rolePenalty = 0;

    for (final role in TacticalRole.values) {
      final a = teamA[role]!;
      final b = teamB[role]!;
      final sumA = a.fold(
        0.0,
        (sum, p) => sum + (balancingRatings[p.id] ?? p.rating),
      );
      final sumB = b.fold(
        0.0,
        (sum, p) => sum + (balancingRatings[p.id] ?? p.rating),
      );
      totalA += sumA;
      totalB += sumB;
      if (a.isNotEmpty && b.isNotEmpty) {
        rolePenalty += ((sumA / a.length) - (sumB / b.length)).abs();
      }
    }

    return (totalA - totalB).abs() * 2.4 + rolePenalty;
  }

  Map<String, Player> _assignPlayersToSlots({
    required Formation formation,
    required Map<TacticalRole, List<Player>> playersByRole,
    required Map<int, double> balancingRatings,
  }) {
    final result = <String, Player>{};
    for (final role in TacticalRole.values) {
      final slots = formation.slots.where((slot) => slot.role == role).toList()
        ..sort((a, b) => a.x.compareTo(b.x));
      final players = [...playersByRole[role]!]
        ..sort((a, b) {
          final sideCompare = _horizontalBias(a.position).compareTo(_horizontalBias(b.position));
          if (sideCompare != 0) return sideCompare;
          return (balancingRatings[b.id] ?? b.rating)
              .compareTo(balancingRatings[a.id] ?? a.rating);
        });
      for (int i = 0; i < slots.length; i++) {
        result[slots[i].id] = players[i];
      }
    }
    return result;
  }

  int _horizontalBias(Position position) {
    switch (position) {
      case Position.leftBack:
      case Position.leftWing:
        return -1;
      case Position.rightBack:
      case Position.rightWing:
        return 1;
      case Position.goalkeeper:
      case Position.centerBack:
      case Position.midfield:
      case Position.striker:
        return 0;
    }
  }
}

class _Candidate {
  final Map<TacticalRole, List<Player>> teamAByRole;
  final Map<TacticalRole, List<Player>> teamBByRole;
  final double score;

  const _Candidate(this.teamAByRole, this.teamBByRole, this.score);
}
