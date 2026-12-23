import 'package:flutter/material.dart';

import '../models/match_record.dart';
import '../models/match_event.dart';
import '../services/app_controller.dart';
import 'goal_video_dialog.dart';

class CareerRecords {
  final int goals, assists, contributions, winStreak;
  const CareerRecords(this.goals, this.assists, this.contributions, this.winStreak);

  factory CareerRecords.fromMatches(int id, Iterable<MatchRecord> matches) {
    final ordered = matches.where((m) => m.isCompleted && m.containsPlayer(id)).toList()
      ..sort((a, b) => a.playedAt.compareTo(b.playedAt));
    int goals = 0, assists = 0, contributions = 0, streak = 0, best = 0;
    for (final m in ordered) {
      final g = m.goalsForPlayer(id), a = m.assistsForPlayer(id);
      if (g > goals) goals = g;
      if (a > assists) assists = a;
      if (g + a > contributions) contributions = g + a;
      streak = m.playerWasWinner(id) ? streak + 1 : 0;
      if (streak > best) best = streak;
    }
    return CareerRecords(goals, assists, contributions, best);
  }
}

class PlayerCareerPanel extends StatelessWidget {
  final AppController controller;
  final int playerId;
  const PlayerCareerPanel({super.key, required this.controller, required this.playerId});

  String _date(DateTime d) => '${d.day}.${d.month}.${d.year}';

  Future<void> _play(BuildContext context, MatchRecord match, MatchEvent event) async {
    final path = event.videoPath;
    if (path == null || path.isEmpty) return;
    try {
      final url = await controller.goalVideoSignedUrl(path);
      if (!context.mounted) return;
      await showDialog<void>(context: context, builder: (_) => GoalVideoDialog(
        url: url, title: "${event.minute ?? '?'}' ${event.playerName}",
        onReport: controller.isAuthenticated ? (reason) => controller.reportGoalVideo(match: match, event: event, reason: reason) : null,
        onBlockUploader: controller.isAuthenticated ? () => controller.blockGoalVideoUploader(event) : null,
      ));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Video açılamadı. Bağlantını ve erişim iznini kontrol et.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = controller.matchesForPlayer(playerId).where((m) => m.isCompleted).toList();
    final records = CareerRecords.fromMatches(playerId, matches);
    final clips = <(MatchRecord, MatchEvent)>[];
    for (final match in matches) {
      for (final event in match.events) {
        if (event.playerId == playerId && event.type.supportsGoalVideo && event.hasVideo) clips.add((match, event));
      }
    }
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final metrics = [('En çok gol', records.goals, Icons.sports_soccer), ('En çok asist', records.assists, Icons.assistant_direction_outlined), ('En çok gol + asist', records.contributions, Icons.add_chart), ('En uzun galibiyet serisi', records.winStreak, Icons.trending_up)];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Kariyer rekorları', style: theme.textTheme.titleLarge),
        const Text('Tamamlanan maçlardaki kişisel en iyi değerler.'),
        const SizedBox(height: 12),
        if (matches.isEmpty) const Text('Henüz tamamlanmış maç yok.') else
        LayoutBuilder(builder: (context, c) {
          final columns = c.maxWidth >= 680 ? 4 : c.maxWidth >= 280 ? 2 : 1;
          final width = (c.maxWidth - (columns - 1) * 8) / columns;
          return Wrap(spacing: 8, runSpacing: 8, children: metrics.map((m) => SizedBox(width: width, child: Container(
            padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(m.$3, color: scheme.onSurfaceVariant), const SizedBox(height: 8), Text('${m.$2}', style: theme.textTheme.headlineSmall), Text(m.$1)]),
          ))).toList());
        }),
      ]))),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Gol videoları (${clips.length})', style: theme.textTheme.titleLarge),
        const Text('Maç geçmişindeki kayıtlı gol videoların.'),
        if (clips.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Henüz gol videosu eklenmemiş.')),
        ...clips.take(5).map((clip) => ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.play_circle_outline), title: Text(clip.$1.title), subtitle: Text('${_date(clip.$1.playedAt)} • ${clip.$2.minute ?? "?"}. dakika'), trailing: const Icon(Icons.chevron_right), onTap: () => _play(context, clip.$1, clip.$2))),
        if (clips.length > 5) TextButton(onPressed: () => showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(title: const Text('Tüm gol videoları'), content: SizedBox(width: 480, child: ListView.builder(shrinkWrap: true, itemCount: clips.length, itemBuilder: (_, i) { final clip = clips[i]; return ListTile(title: Text(clip.$1.title), subtitle: Text('${_date(clip.$1.playedAt)} • ${clip.$2.minute ?? "?"}. dakika'), leading: const Icon(Icons.play_circle_outline), onTap: () => _play(dialogContext, clip.$1, clip.$2)); })), actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Kapat'))])), child: const Text('Tüm videoları gör')),
      ]))),
    ]);
  }
}
