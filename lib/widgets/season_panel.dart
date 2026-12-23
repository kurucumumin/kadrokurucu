import 'package:flutter/material.dart';
import '../models/match_record.dart';
import '../services/app_controller.dart';

class SeasonPanel extends StatefulWidget {
  final AppController controller;
  const SeasonPanel({super.key, required this.controller});
  @override
  State<SeasonPanel> createState() => _SeasonPanelState();
}
class _SeasonPanelState extends State<SeasonPanel> {
  int? _year;
  int _month = 0;
  static const _months = ['Tüm yıl','Ocak','Şubat','Mart','Nisan','Mayıs','Haziran','Temmuz','Ağustos','Eylül','Ekim','Kasım','Aralık'];
  @override
  Widget build(BuildContext context) {
    final completed = widget.controller.matches.where((m) => m.isCompleted).toList();
    final years = {DateTime.now().year, ...completed.map((m) => m.playedAt.toLocal().year)}.toList()..sort((a,b) => b.compareTo(a));
    final year = years.contains(_year) ? _year! : years.first;
    final matches = completed.where((m) {final d = m.playedAt.toLocal(); return d.year == year && (_month == 0 || d.month == _month);}).toList()..sort((a,b) => b.playedAt.compareTo(a.playedAt));
    final rows = <int, _SeasonRow>{};
    for (final m in matches) {
      for (final p in m.allPlayers) {
        final r = rows.putIfAbsent(p.id, () => _SeasonRow(p.name));
        r.games++; r.goals += m.goalsForPlayer(p.id); r.assists += m.assistsForPlayer(p.id);
        if (m.playerWasWinner(p.id)) r.wins++;
        if (!m.mvpVotingOpen && m.playerWasMvp(p.id)) r.mvp++;
      }
    }
    final scheme = Theme.of(context).colorScheme;
    Widget board(String title, IconData icon, int Function(_SeasonRow) score) {
      final list = rows.values.where((r) => score(r) > 0).toList()..sort((a,b) {final c = score(b).compareTo(score(a)); return c != 0 ? c : a.name.compareTo(b.name);});
      return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(icon, color: scheme.primary), const SizedBox(width: 8), Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)))]),
        if (list.isEmpty) const Padding(padding: EdgeInsets.all(10), child: Text('Henüz veri yok.')),
        for (final r in list.take(5)) ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(score(r) == score(list.first) ? Icons.emoji_events : Icons.person_outline, color: score(r) == score(list.first) ? Colors.amber.shade700 : null), title: Text(r.name), trailing: Text('${score(r)}', style: const TextStyle(fontWeight: FontWeight.bold))),
      ])));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Sezon arşivi', style: Theme.of(context).textTheme.titleLarge),
        const Text('Takvim yılı ve ay bazında tamamlanan maçlar.'), const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 8, children: [
          SizedBox(width: 130, child: DropdownButtonFormField<int>(value: year, decoration: const InputDecoration(labelText: 'Yıl'), items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(), onChanged: (v) => setState(() => _year = v))),
          SizedBox(width: 155, child: DropdownButtonFormField<int>(value: _month, decoration: const InputDecoration(labelText: 'Ay'), items: List.generate(13, (i) => DropdownMenuItem(value: i, child: Text(_months[i]))), onChanged: (v) => setState(() => _month = v ?? 0))),
        ]), const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 6, children: [Chip(label: Text('${matches.length} maç')), Chip(label: Text('${rows.length} oyuncu')), Chip(label: Text('${matches.fold<int>(0, (n,m) => n + m.scoreA + m.scoreB)} gol'))]),
      ]))),
      LayoutBuilder(builder: (context, c) {final w = c.maxWidth >= 700 ? (c.maxWidth - 12)/2 : c.maxWidth; return Wrap(spacing: 12, runSpacing: 8, children: [
        SizedBox(width: w, child: board('Gol krallığı', Icons.sports_soccer, (r) => r.goals)),
        SizedBox(width: w, child: board('Asist krallığı', Icons.assistant_direction_outlined, (r) => r.assists)),
        SizedBox(width: w, child: board('MVP krallığı', Icons.emoji_events_outlined, (r) => r.mvp)),
        SizedBox(width: w, child: board('Galibiyet', Icons.trending_up, (r) => r.wins)),
      ]);}),
      const SizedBox(height: 12), Text('Sezon maçları', style: Theme.of(context).textTheme.titleMedium),
      if (matches.isEmpty) const Text('Bu dönemde tamamlanmış maç yok.'),
      for (final MatchRecord m in matches) Card(child: ListTile(title: Text(m.title), subtitle: Text('${m.playedAt.toLocal().day}.${m.playedAt.toLocal().month}.${m.playedAt.toLocal().year}'), trailing: Text('${m.scoreA} - ${m.scoreB}', style: const TextStyle(fontWeight: FontWeight.w900)))),
    ]);
  }
}
class _SeasonRow {
  final String name;
  int games = 0, goals = 0, assists = 0, wins = 0, mvp = 0;
  _SeasonRow(this.name);
}
