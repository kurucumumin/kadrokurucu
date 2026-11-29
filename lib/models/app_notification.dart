class AppNotification {
  final int id;
  final String userId;
  final String type;
  final String title;
  final String body;
  final String? matchId;
  final DateTime createdAt;
  final DateTime? readAt;

  const AppNotification({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.matchId,
    this.readAt,
  });

  bool get isRead => readAt != null;

  AppNotification copyWith({
    DateTime? readAt,
    bool clearReadAt = false,
  }) {
    return AppNotification(
      id: id,
      userId: userId,
      type: type,
      title: title,
      body: body,
      matchId: matchId,
      createdAt: createdAt,
      readAt: clearReadAt ? null : (readAt ?? this.readAt),
    );
  }

  factory AppNotification.fromMap(Map<String, dynamic> row) {
    return AppNotification(
      id: (row['id'] as num?)?.toInt() ?? 0,
      userId: row['user_id']?.toString() ?? '',
      type: row['type']?.toString() ?? 'info',
      title: row['title']?.toString() ?? 'Bildirim',
      body: row['body']?.toString() ?? '',
      matchId: row['match_id']?.toString(),
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      readAt: DateTime.tryParse(row['read_at']?.toString() ?? '')?.toLocal(),
    );
  }
}
