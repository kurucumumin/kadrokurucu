import 'sport_type.dart';

class CourtPlayer {
  const CourtPlayer({required this.id, required this.name, this.position, this.rating, this.additionalPositions = const []});
  final int id;
  final String name;
  final String? position;
  final List<String> additionalPositions;
  List<String> get positions => {if(position != null) position!, ...additionalPositions}.toList();
  CourtPlayer withPosition(String selected) => CourtPlayer(id: id, name: name, position: selected, rating: rating, additionalPositions: additionalPositions);
  final double? rating;
  double get strength => rating ?? 3.0;
  factory CourtPlayer.fromJson(Map<String, dynamic> json) => CourtPlayer(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String,
    position: json['position'] as String?,
    rating: (json['rating'] as num?)?.toDouble(),
  );
}

class CourtTeams {
  const CourtTeams(this.a, this.b);
  final List<CourtPlayer> a, b;
  double get strengthA => a.fold<double>(0, (sum, p) => sum + p.strength);
  double get strengthB => b.fold<double>(0, (sum, p) => sum + p.strength);
}

CourtTeams balanceCourtTeams(
  List<CourtPlayer> players,
  int size, {
  SportType? sport,
}) {
  if (size < 2 ||
      size > 6 ||
      players.length != size * 2 ||
      players.map((p) => p.id).toSet().length != players.length) {
    throw ArgumentError('Select exactly two full teams of distinct players.');
  }

  final isVolleyball = sport == SportType.volleyball;
  if (isVolleyball) {
    final setterCount = players.where((p) => p.position == 'setter').length;
    if (setterCount < 2) {
      throw ArgumentError('Voleybolda iki takım için en az 2 pasör seçmelisin.');
    }
  }

  CourtTeams? best;
  var bestCost = double.infinity;
  for (var mask = 1; mask < (1 << players.length); mask += 2) {
    final a = <CourtPlayer>[], b = <CourtPlayer>[];
    for (var i = 0; i < players.length; i++) {
      ((mask & (1 << i)) != 0 ? a : b).add(players[i]);
    }
    if (a.length != size) continue;

    if (isVolleyball) {
      final setterA = a.where((p) => p.position == 'setter').length;
      final setterB = b.where((p) => p.position == 'setter').length;
      if (setterA == 0 || setterB == 0) continue;
    }

    final teams = CourtTeams(a, b);
    final ratingDiff = (teams.strengthA - teams.strengthB).abs();

    double cost;
    if (isVolleyball) {
      cost = ratingDiff;
    } else {
      var imbalance = 0;
      for (final pos in players.map((p) => p.position).whereType<String>().toSet()) {
        imbalance += (a.where((p) => p.position == pos).length -
                b.where((p) => p.position == pos).length)
            .abs();
      }
      cost = ratingDiff + .25 * imbalance;
    }

    if (cost < bestCost) {
      bestCost = cost;
      best = teams;
    }
  }

  if (best == null) {
    if (isVolleyball) {
      throw ArgumentError('Seçilen oyuncularla her iki takıma da pasör yerleştirilemiyor.');
    }
    throw ArgumentError('Dengeli takım oluşturulamadı.');
  }
  return best;
}


/// Returns a new roster without rerunning the balancing algorithm.
/// A player from the opposite team is swapped; a reserve replaces the player.
CourtTeams changeCourtPlayer(CourtTeams teams, String team, int outgoing,
    CourtPlayer incoming, {required SportType sport, required bool swap}) {
  if (team != 'A' && team != 'B') throw ArgumentError('Geçersiz takım.');
  final a = [...teams.a], b = [...teams.b];
  final source = team == 'A' ? a : b;
  final other = team == 'A' ? b : a;
  final index = source.indexWhere((p) => p.id == outgoing);
  if (index < 0 || incoming.id == outgoing || source.any((p) => p.id == incoming.id)) {
    throw ArgumentError('Geçersiz oyuncu seçimi.');
  }
  final otherIndex = other.indexWhere((p) => p.id == incoming.id);
  if (swap) {
    if (otherIndex < 0) throw ArgumentError('Oyuncu karşı takımda değil.');
    final old = source[index];
    if (old.position == null || old.position != other[otherIndex].position) throw ArgumentError('Takımlar arasında mevkiler aynı olmalı.');
    source[index] = other[otherIndex];
    other[otherIndex] = old;
  } else {
    if (otherIndex >= 0 || incoming.position == null) throw ArgumentError('Geçersiz yedek oyuncu.');
    source[index] = incoming;
  }
  if (sport == SportType.volleyball &&
      (!a.any((p) => p.position == 'setter') || !b.any((p) => p.position == 'setter'))) {
    throw ArgumentError('Her iki takımda da en az bir pasör kalmalı.');
  }
  return CourtTeams(a, b);
}

/// Slot order: 6v6 front center, front left, front right, back center,
/// back left, back right; 4v4 front center, left, right, back center;
/// 2v2 front center, back center. This is a representative layout, not rotation.
List<CourtPlayer> volleyballCourtOrder(List<CourtPlayer> roster) {
  if (roster.isEmpty) return [];
  if (![2, 4, 6].contains(roster.length)) return [...roster];
  final pending = [...roster]..sort((a, b) => a.id.compareTo(b.id));
  final slots = List<CourtPlayer?>.filled(roster.length, null);
  void place(String position, List<int> preferences) {
    for (final index in preferences) {
      if (slots[index] != null) continue;
      final i = pending.indexWhere((p) => p.position == position);
      if (i < 0) break;
      slots[index] = pending.removeAt(i);
    }
  }
  final lastCenter = roster.length == 2 ? 1 : 3;
  final sides = roster.length == 2 ? <int>[] : [1, 2];
  final backSides = roster.length == 6 ? [4, 5] : <int>[];
  // Reserve the front centre for the primary setter; a second setter can
  // occupy the back centre if available.
  place('setter', [0]);
  place('setter', [lastCenter]);
  place('libero', [lastCenter, ...backSides]);
  place('opposite', [...sides.reversed, ...backSides.reversed]);
  place('middle', [...sides, lastCenter, ...backSides]);
  place('outside', [...sides, ...backSides, lastCenter]);
  for (var i = 0; i < slots.length; i++) {
    slots[i] ??= pending.removeAt(0);
  }
  return slots.cast<CourtPlayer>();
}
