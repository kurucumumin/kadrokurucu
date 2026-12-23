import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../services/app_controller.dart';

Future<String?> showNotificationCenter(
  BuildContext context,
  AppController controller,
) async {
  final compact = MediaQuery.sizeOf(context).width < 650;
  if (compact) {
    return showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (context) => FractionallySizedBox(
        heightFactor: .9,
        child: NotificationCenter(controller: controller),
      ),
    );
  }
  return showDialog<String>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 620,
        height: 720,
        child: NotificationCenter(controller: controller),
      ),
    ),
  );
}

class NotificationCenter extends StatefulWidget {
  final AppController controller;

  const NotificationCenter({super.key, required this.controller});

  @override
  State<NotificationCenter> createState() => _NotificationCenterState();
}

class _NotificationCenterState extends State<NotificationCenter> {
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 650;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final allItems = widget.controller.notifications;
        final unreadCount = widget.controller.unreadNotificationCount;
        final items = _unreadOnly
            ? allItems.where((item) => !item.isRead).toList()
            : allItems;
        final sections = _groupItems(items);

        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 16 : 20, 8, 8, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: unreadCount > 0
                          ? scheme.primaryContainer
                          : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      unreadCount > 0
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_none_outlined,
                      color: unreadCount > 0
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bildirimler',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          unreadCount == 0
                              ? 'Yeni bildirimin yok.'
                              : '$unreadCount okunmamış bildirim',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    tooltip: 'Kapat',
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 16 : 20, 0, compact ? 16 : 20, 12),
              child: Row(
                children: [
                  ChoiceChip(
                    selected: !_unreadOnly,
                    label: Text('Tümü (${allItems.length})'),
                    onSelected: (_) => setState(() => _unreadOnly = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    selected: _unreadOnly,
                    label: Text('Okunmamış ($unreadCount)'),
                    onSelected: (_) => setState(() => _unreadOnly = true),
                  ),
                  const Spacer(),
                  if (unreadCount > 0 && !compact)
                    TextButton.icon(
                      onPressed: widget.controller.markAllNotificationsRead,
                      icon: const Icon(Icons.done_all, size: 18),
                      label: const Text('Tümünü okundu yap'),
                    )
                  else if (unreadCount > 0)
                    IconButton(
                      onPressed: widget.controller.markAllNotificationsRead,
                      icon: const Icon(Icons.done_all),
                      tooltip: 'Tümünü okundu yap',
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Expanded(
              child: items.isEmpty
                  ? _EmptyNotifications(unreadOnly: _unreadOnly)
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        compact ? 12 : 16,
                        12,
                        compact ? 12 : 16,
                        24,
                      ),
                      itemCount: sections.length,
                      itemBuilder: (context, sectionIndex) {
                        final section = sections[sectionIndex];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                              child: Text(
                                section.label,
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w900,
                                    ),
                              ),
                            ),
                            ...section.items.map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _NotificationTile(
                                  controller: widget.controller,
                                  item: item,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  List<_NotificationSection> _groupItems(List<AppNotification> items) {
    final buckets = <String, List<AppNotification>>{};
    for (final item in items) {
      final label = _dateSection(item.createdAt);
      buckets.putIfAbsent(label, () => <AppNotification>[]).add(item);
    }

    const order = ['Bugün', 'Dün', 'Bu hafta', 'Daha eski'];
    return [
      for (final label in order)
        if ((buckets[label] ?? const <AppNotification>[]).isNotEmpty)
          _NotificationSection(label, buckets[label]!),
    ];
  }

  String _dateSection(DateTime value) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(value.year, value.month, value.day);
    final days = today.difference(date).inDays;
    if (days <= 0) return 'Bugün';
    if (days == 1) return 'Dün';
    if (days < 7) return 'Bu hafta';
    return 'Daha eski';
  }
}

class _NotificationSection {
  final String label;
  final List<AppNotification> items;

  const _NotificationSection(this.label, this.items);
}

class _EmptyNotifications extends StatelessWidget {
  final bool unreadOnly;

  const _EmptyNotifications({required this.unreadOnly});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withOpacity(.55),
                shape: BoxShape.circle,
              ),
              child: Icon(
                unreadOnly ? Icons.done_all : Icons.notifications_none_outlined,
                size: 34,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              unreadOnly ? 'Hepsi okundu' : 'Henüz bildirimin yok',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 5),
            Text(
              unreadOnly
                  ? 'Yeni bildirim geldiğinde burada görünecek.'
                  : 'Maç, kadro ve katılım güncellemelerini burada göreceksin.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final AppController controller;
  final AppNotification item;

  const _NotificationTile({required this.controller, required this.item});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = _accentFor(item.type, scheme);
    final actionLabel = _actionLabel(item.type);

    return Material(
      color: item.isRead
          ? scheme.surfaceContainerHighest.withOpacity(.18)
          : accent.withOpacity(.09),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: item.isRead
              ? scheme.outlineVariant.withOpacity(.55)
              : accent.withOpacity(.35),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openNotification(context),
        child: Stack(
          children: [
            if (!item.isRead)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 4, color: accent),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accent.withOpacity(.13),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(_iconFor(item.type), color: accent),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight: item.isRead
                                      ? FontWeight.w800
                                      : FontWeight.w900,
                                ),
                              ),
                            ),
                            if (!item.isRead)
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(top: 5, left: 8),
                                decoration: BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                        if (item.body.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.body,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.28,
                                ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.schedule_outlined,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _timeLabel(item.createdAt),
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const Spacer(),
                            if (!item.isRead)
                              TextButton(
                                onPressed: () => controller.markNotificationRead(item),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                ),
                                child: const Text('Okundu'),
                              ),
                          ],
                        ),
                        if (item.matchId != null) ...[
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FilledButton.tonalIcon(
                              onPressed: () => _openNotification(context),
                              icon: Icon(_actionIcon(item.type), size: 18),
                              label: Text(actionLabel),
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openNotification(BuildContext context) async {
    await controller.markNotificationRead(item);
    if (!context.mounted) return;
    if (item.matchId != null) {
      Navigator.pop(context, item.matchId);
    }
  }

  static IconData _iconFor(String type) => switch (type) {
        'match_created' => Icons.event_available_outlined,
        'mvp_open' => Icons.how_to_vote_outlined,
        'mvp_reminder' => Icons.timer_outlined,
        'mvp_result' => Icons.emoji_events_outlined,
        'match_reminder' => Icons.alarm_outlined,
        'attendance_reminder' => Icons.how_to_reg_outlined,
        'lineup_ready' => Icons.groups_2_outlined,
        'live_started' => Icons.sensors_outlined,
        'match_completed' => Icons.emoji_events_outlined,
        _ => Icons.notifications_outlined,
      };

  static IconData _actionIcon(String type) => switch (type) {
        'attendance_reminder' => Icons.how_to_reg_outlined,
        'lineup_ready' => Icons.groups_2_outlined,
        'live_started' => Icons.sensors_outlined,
        'match_completed' => Icons.visibility_outlined,
        _ => Icons.arrow_forward,
      };

  static String _actionLabel(String type) => switch (type) {
        'attendance_reminder' => 'Katılımını bildir',
        'lineup_ready' => 'Kadroyu gör',
        'live_started' => 'Canlı maça git',
        'match_completed' => 'Sonucu gör',
        'mvp_open' => 'Oy ver',
        'mvp_reminder' => 'Oylamaya git',
        'mvp_result' => 'MVP sonucunu gör',
        'match_reminder' => 'Maçı gör',
        _ => 'Maça git',
      };

  static Color _accentFor(String type, ColorScheme scheme) => switch (type) {
        'match_created' => const Color(0xFF1565C0),
        'mvp_open' => const Color(0xFF6A1B9A),
        'mvp_reminder' => const Color(0xFFF57C00),
        'mvp_result' => const Color(0xFF9A6700),
        'match_reminder' => const Color(0xFF1565C0),
        'attendance_reminder' => const Color(0xFFF57C00),
        'lineup_ready' => const Color(0xFF6A1B9A),
        'live_started' => const Color(0xFFC62828),
        'match_completed' => const Color(0xFF2E7D32),
        _ => scheme.primary,
      };

  static String _timeLabel(DateTime value) {
    final now = DateTime.now();
    final diff = now.difference(value);
    if (diff.inMinutes < 1) return 'Şimdi';
    if (diff.inMinutes < 60) return '${diff.inMinutes} dk önce';
    if (diff.inHours < 24) return '${diff.inHours} sa önce';
    return '${value.day.toString().padLeft(2, '0')}.${value.month.toString().padLeft(2, '0')}.${value.year} • ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
  }
}
