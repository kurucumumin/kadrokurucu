import 'position.dart';

class Player {
  final int id;
  final bool footballEnabled;
  final String name;
  final Position position;
  final List<Position> additionalPositions;

  List<Position> get positions => {position, ...additionalPositions}.toList();
  final double rating;
  final bool isAvailableThisWeek;
  final String? authUserId;

  const Player({
    required this.id,
    this.footballEnabled = true,
    required this.name,
    required this.position,
    this.additionalPositions = const [],
    required this.rating,
    this.isAvailableThisWeek = true,
    this.authUserId,
  });

  Player copyWith({
    int? id,
    bool? footballEnabled,
    String? name,
    Position? position,
    List<Position>? additionalPositions,
    double? rating,
    bool? isAvailableThisWeek,
    String? authUserId,
    bool clearAuthUserId = false,
  }) {
    return Player(
      id: id ?? this.id,
      footballEnabled: footballEnabled ?? this.footballEnabled,
      name: name ?? this.name,
      position: position ?? this.position,
      additionalPositions: additionalPositions ?? this.additionalPositions,
      rating: rating ?? this.rating,
      isAvailableThisWeek: isAvailableThisWeek ?? this.isAvailableThisWeek,
      authUserId: clearAuthUserId ? null : (authUserId ?? this.authUserId),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'footballEnabled': footballEnabled,
        'name': name,
        'position': position.name,
        'additionalPositions': additionalPositions.map((p) => p.name).toList(),
        'rating': rating,
        'available': isAvailableThisWeek,
        'authUserId': authUserId,
      };

  factory Player.fromJson(Map<String, dynamic> json) {
    final rawPosition = json['position']?.toString();
    final position = Position.values.firstWhere(
      (item) => item.name == rawPosition,
      orElse: () => Position.midfield,
    );

    return Player(
      footballEnabled: json['footballEnabled'] as bool? ?? true,
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      position: position,
      additionalPositions: parseAdditionalPositions(json['additionalPositions'], position),
      rating: (json['rating'] as num?)?.toDouble() ?? 3.0,
      isAvailableThisWeek: json['available'] as bool? ?? false,
      authUserId: json['authUserId']?.toString(),
    );
  }
}

/// Ignore unknown or duplicated codes in older caches and server rows.
List<Position> parseAdditionalPositions(Object? raw, Position primary) {
  if (raw is! List) return const [];
  return Position.values.where((p) => p != primary && raw.contains(p.name)).toList();
}
