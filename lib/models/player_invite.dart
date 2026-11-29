class PlayerInvite {
  final String code;
  final int playerId;
  final String playerName;
  final DateTime expiresAt;

  const PlayerInvite({
    required this.code,
    required this.playerId,
    required this.playerName,
    required this.expiresAt,
  });

  factory PlayerInvite.fromMap(Map<String, dynamic> row) {
    return PlayerInvite(
      code: row['code']?.toString() ?? '',
      playerId: (row['player_id'] as num?)?.toInt() ?? 0,
      playerName: row['player_name']?.toString() ?? '',
      expiresAt: DateTime.tryParse(row['expires_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now().add(const Duration(days: 7)),
    );
  }
}
