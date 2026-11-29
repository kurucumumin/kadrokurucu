class BlockedUser {
  final String userId;
  final String displayName;
  final DateTime? createdAt;

  const BlockedUser({
    required this.userId,
    required this.displayName,
    this.createdAt,
  });
}
