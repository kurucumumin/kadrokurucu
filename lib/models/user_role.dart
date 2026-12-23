enum UserRole {
  player,
  organizer,
  admin,
}

UserRole userRoleFromDb(String? value) {
  return switch (value) {
    'admin' => UserRole.admin,
    'organizer' => UserRole.organizer,
    _ => UserRole.player,
  };
}

extension UserRoleX on UserRole {
  String get dbValue => name;

  String get label => switch (this) {
        UserRole.player => 'Oyuncu',
        UserRole.organizer => 'Organizatör',
        UserRole.admin => 'Admin',
      };

  bool get canManageMatches => this == UserRole.organizer || this == UserRole.admin;
  bool get canManagePlayers => this == UserRole.organizer || this == UserRole.admin;
  bool get isAdmin => this == UserRole.admin;
}

class AppUser {
  final String userId;
  final String email;
  final UserRole role;
  final int? playerId;
  final bool isOwner;
  final String? displayName;

  const AppUser({
    required this.userId,
    required this.email,
    required this.role,
    this.playerId,
    this.isOwner = false,
    this.displayName,
  });

  AppUser copyWith({
    String? userId,
    String? email,
    UserRole? role,
    int? playerId,
    bool clearPlayer = false,
  }) {
    return AppUser(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      role: role ?? this.role,
      playerId: clearPlayer ? null : (playerId ?? this.playerId),
      isOwner: isOwner,
      displayName: displayName,
    );
  }
}
