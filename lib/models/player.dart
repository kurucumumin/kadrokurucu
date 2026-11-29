import 'position.dart';

class Player {
  final int id;
  final String name;
  final Position position;
  final double rating;
  final bool isAvailableThisWeek;
  final String? authUserId;

  const Player({
    required this.id,
    required this.name,
    required this.position,
    required this.rating,
    this.isAvailableThisWeek = true,
    this.authUserId,
  });

  Player copyWith({
    int? id,
    String? name,
    Position? position,
    double? rating,
    bool? isAvailableThisWeek,
    String? authUserId,
    bool clearAuthUserId = false,
  }) {
    return Player(
      id: id ?? this.id,
      name: name ?? this.name,
      position: position ?? this.position,
      rating: rating ?? this.rating,
      isAvailableThisWeek: isAvailableThisWeek ?? this.isAvailableThisWeek,
      authUserId: clearAuthUserId ? null : (authUserId ?? this.authUserId),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'position': position.name,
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
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      position: position,
      rating: (json['rating'] as num?)?.toDouble() ?? 3.0,
      isAvailableThisWeek: json['available'] as bool? ?? false,
      authUserId: json['authUserId']?.toString(),
    );
  }
}
