import '../widgets/player_profile_sheet.dart';
import 'package:flutter/material.dart';

import '../models/match_record.dart';
import '../models/position.dart';
import '../services/app_controller.dart';
import '../ui/responsive.dart';
import '../widgets/season_panel.dart';
import '../widgets/player_career_panel.dart';
import '../widgets/social_card_dialog.dart';
import '../widgets/profile_role_badge.dart';

class StatsHubPage extends StatefulWidget {
  final AppController controller;

  const StatsHubPage({super.key, required this.controller});

  @override
  State<StatsHubPage> createState() => _StatsHubPageState();
}

class _StatsHubPageState extends State<StatsHubPage> {
  int _tab = 0;
  int? _viewPlayerId;
  int? _comparePlayerId;
  int _historyLimit = 5;
  int _photoRefresh = 0;

  String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}.${value.month.toString().padLeft(2, '0')}.${value.year}';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final stats = widget.controller.statistics();
        final selected = widget.controller.selectedPlayerId;
        final preferredId = _viewPlayerId ?? selected;
        final effectiveId = stats.any((item) => item.player.id == preferredId) ? preferredId : (stats.isEmpty ? null : stats.first.player.id);
        PlayerStatistics? effectiveStats;
        if (effectiveId != null) {
          for (final item in stats) {
            if (item.player.id == effectiveId) {
              effectiveStats = item;
              break;
            }
          }
        }

        return ResponsivePage(
          child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: context.isCompact ? double.infinity : null,
                    child: SegmentedButton<int>(
                      showSelectedIcon: !context.isCompact,
                      segments: [
                        ButtonSegment(
                          value: 0,
                          icon: context.isCompact ? null : const Icon(Icons.person_outline),
                          label: Text(context.isCompact ? 'Profil' : 'Oyuncu Profili'),
                        ),
                        ButtonSegment(
                          value: 1,
                          icon: context.isCompact ? null : const Icon(Icons.emoji_events_outlined),
                          label: Text('Liderlik'),
                        ),
                        const ButtonSegment(value: 2, label: Text('Sezon')),
                      ],
                      selected: {_tab},
                      onSelectionChanged: (value) => setState(() => _tab = value.first),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_tab == 2)
                    SeasonPanel(controller: widget.controller)
                  else if (_tab == 1)
                    _buildLeaderboards(stats)
                  else
                    _buildProfile(stats, effectiveStats, selected),
                ],
          ),
        );
      },
    );
  }

  Widget _header() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(context.isCompact ? 16 : 22),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .55)),
      ),
      child: Row(
        children: [
          Icon(Icons.insights_outlined, size: context.isCompact ? 30 : 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'İstatistik Merkezi',
                  style: TextStyle(
                    fontSize: context.isCompact ? 19 : 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                const Text('Oyuncu profilleri, son form ve liderlik tabloları.'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfile(
    List<PlayerStatistics> allStats,
    PlayerStatistics? stats,
    int? authenticatedPlayerId,
  ) {
    if (allStats.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: Text('Henüz oyuncu istatistiği yok.')),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final player = stats?.player;
    if (player == null || stats == null) return const SizedBox.shrink();
    final matches = widget.controller.matchesForPlayer(player.id).where((match) => match.isCompleted).take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<int>(
            key: ValueKey(player.id),
            isExpanded: true,
            value: player.id,
            decoration: const InputDecoration(
              labelText: 'Oyuncu profili seç',
              prefixIcon: Icon(Icons.person_search_outlined),
            ),
            items: allStats
                .map((item) => DropdownMenuItem(value: item.player.id, child: Text(item.player.name)))
                .toList(),
            onChanged: (value) => setState(() { _viewPlayerId = value; _comparePlayerId = null; }),
          ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(context.isCompact ? 16 : 22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [scheme.primaryContainer, scheme.secondaryContainer.withValues(alpha: .65)],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final avatar = InkWell(onTap: () async { await showPlayerProfile(context, widget.controller, player); if (mounted) setState(() => _photoRefresh++); }, borderRadius: BorderRadius.circular(40), child: ProfilePhoto(key: ValueKey('${player.id}-$_photoRefresh'), controller: widget.controller,
                playerId: player.id, name: player.name, radius: 38));
              final info = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(player.name, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(
                    positionToText(player.position),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _ratingPill('Yetenek', player.rating, scheme.primary),
                      _ratingPill('Form', stats.formRating, scheme.tertiary),
                      _ratingPill('Denge', stats.effectiveRating, scheme.secondary),
                    ],
                  ),
                  if (authenticatedPlayerId == player.id) ...[
                    const SizedBox(height: 8),
                    ProfileRoleBadge(role: widget.controller.currentRole),
                    const Text('Senin profilin'),
                  ],
                ],
              );
              return constraints.maxWidth < 560
                  ? Column(children: [avatar, const SizedBox(height: 12), info])
                  : Row(children: [avatar, const SizedBox(width: 18), Expanded(child: info)]);
            },
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth >= 800
                ? (constraints.maxWidth - 18) / 4
                : (constraints.maxWidth - 8) / 2;
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _metric('Maç', '${stats.matches}', Icons.sports_soccer_outlined, width),
                _metric('Galibiyet', '${stats.wins}', Icons.emoji_events_outlined, width),
                _metric('Gol', '${stats.goals}', Icons.sports_soccer, width),
                _metric('Asist', '${stats.assists}', Icons.assistant_direction_outlined, width),
                _metric('G+A', '${stats.goalContributions}', Icons.add_chart, width),
                _metric('Kazanma', '%${stats.winRate.round()}', Icons.trending_up, width),
                _metric('MVP', '${stats.mvpAwards}', Icons.workspace_premium_outlined, width),
                _metric('Form', stats.formRating.toStringAsFixed(1), Icons.local_fire_department_outlined, width),
                _metric('Penaltı', '${stats.penaltyGoals}', Icons.sports_score, width),
                _metric('K.Kale', '${stats.ownGoals}', Icons.u_turn_left, width),
                _metric('Sarı Kart', '${stats.yellowCards}', Icons.style_outlined, width),
                _metric('Kırmızı Kart', '${stats.redCards}', Icons.crop_portrait, width),
                _metric('P. Kaçtı', '${stats.penaltyMisses}', Icons.cancel_outlined, width),
                _metric('P. Kurtardı', '${stats.penaltySaves}', Icons.sports_handball, width),
                _metric('Sakatlık', '${stats.injuries}', Icons.healing_outlined, width),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(onPressed: () => showSocialCard(context, heading: 'Oyuncu istatistikleri', headline: player.name, subtitle: 'Tüm zamanlar', details: ['${stats.matches} maç • ${stats.wins} galibiyet', '${stats.goals} gol • ${stats.assists} asist', '${stats.mvpAwards} MVP • %${stats.winRate.round()} kazanma']), icon: const Icon(Icons.share_outlined), label: const Text('İstatistik kartını paylaş')),
        const SizedBox(height: 12),
        _performancePanel(player.id),
        const SizedBox(height: 18),
        _comparisonPanel(stats, allStats),
        const SizedBox(height: 18),
        _achievementPanel(stats, allStats),
        const SizedBox(height: 18),
        OutlinedButton.icon(onPressed: () async { await showPlayerProfile(context, widget.controller, player); if (mounted) setState(() => _photoRefresh++); }, icon: const Icon(Icons.badge_outlined), label: const Text('Oyuncu özgeçmişi ve yetenekleri')),
        const SizedBox(height: 12),
        PlayerCareerPanel(controller: widget.controller, playerId: player.id),
        const SizedBox(height: 18),
        Text('Son 5 Maç', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        if (matches.isEmpty)
          const Text('Bu oyuncunun tamamlanmış maç kaydı henüz yok.')
        else
          ...matches.map((match) {
            final complete = match.isCompleted;
            final won = complete && match.playerWasWinner(player.id);
            final lost = complete && match.playerWasLoser(player.id);
            final marker = !complete ? 'P' : won ? 'G' : lost ? 'M' : 'B';
            final color = !complete ? scheme.outline : won ? Colors.green : lost ? scheme.error : Colors.orange;
            return Card(
              margin: const EdgeInsets.only(bottom: 7),
              child: ListTile(
                leading: CircleAvatar(backgroundColor: color.withValues(alpha: .15), child: Text(marker, style: TextStyle(color: color, fontWeight: FontWeight.w900))),
                title: Text(match.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${_date(match.playedAt)}${match.venue.isEmpty ? '' : ' • ${match.venue}'}'),
                trailing: complete
                    ? Text(
                        context.isCompact
                            ? '${match.scoreA}-${match.scoreB}'
                            : '${match.scoreA}-${match.scoreB}  ⚽${match.goalsForPlayer(player.id)}  🅰${match.assistsForPlayer(player.id)}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      )
                    : const Text('Planlandı'),
              ),
            );
          }),
      ],
    );
  }

  Widget _comparisonPanel(PlayerStatistics stats, List<PlayerStatistics> all) {
    final others = all.where((s) => s.player.id != stats.player.id).toList();
    final selectedMatches = others.where((s) => s.player.id == _comparePlayerId);
    final selected = selectedMatches.isEmpty ? null : selectedMatches.first;
    String avg(int count, int games) => games == 0 ? '0.00' : (count / games).toStringAsFixed(2);
    final partnerGames = <int, int>{};
    final partnerWins = <int, int>{};
    for (final match in widget.controller.matchesForPlayer(stats.player.id).where((m) => m.isCompleted)) {
      final team = match.teamForPlayer(stats.player.id) == 'A' ? match.teamA : match.teamB;
      for (final p in team.where((p) => p.id != stats.player.id)) {
        partnerGames.update(p.id, (v) => v + 1, ifAbsent: () => 1);
        if (match.playerWasWinner(stats.player.id)) partnerWins.update(p.id, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    final partners = others.where((s) => (partnerGames[s.player.id] ?? 0) >= 3).toList()
      ..sort((a,b) {
        final r = ((partnerWins[b.player.id] ?? 0) / partnerGames[b.player.id]!).compareTo((partnerWins[a.player.id] ?? 0) / partnerGames[a.player.id]!);
        return r != 0 ? r : partnerGames[b.player.id]!.compareTo(partnerGames[a.player.id]!);
      });
    final partner = partners.isEmpty ? null : partners.first;
    final scheme = Theme.of(context).colorScheme;
    return _statPanel(Icons.compare_arrows, 'Oyuncu karşılaştırma',
      'Performansını diğer oyuncularla karşılaştır.', [
      Row(children: [
        Expanded(child: _miniStat('Gol / maç', avg(stats.goals, stats.matches), Icons.sports_soccer)),
        const SizedBox(width: 10),
        Expanded(child: _miniStat('Asist / maç', avg(stats.assists, stats.matches), Icons.assistant_direction_outlined)),
      ]),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: scheme.primaryContainer.withValues(alpha: .45), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          CircleAvatar(backgroundColor: scheme.primaryContainer, child: Icon(Icons.people_outline, color: scheme.onPrimaryContainer)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('En iyi takım arkadaşın', style: Theme.of(context).textTheme.labelMedium),
            Text(partner?.player.name ?? 'Henüz yeterli veri yok', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text(partner == null ? 'En az 3 ortak maç gerekli.' : '${partnerGames[partner.player.id]} ortak maç • ${partnerWins[partner.player.id] ?? 0} galibiyet'),
          ])),
        ]),
      ),
      const SizedBox(height: 18),
      if (others.isEmpty) const Text('Karşılaştırma için en az iki oyuncu gerekli.'),
      if (others.isNotEmpty) DropdownButtonFormField<int>(
        key: ValueKey('compare-${stats.player.id}-${selected?.player.id}'),
        isExpanded: true, value: selected?.player.id,
        decoration: const InputDecoration(labelText: 'Karşılaştırılacak oyuncu', prefixIcon: Icon(Icons.person_search_outlined), border: OutlineInputBorder()),
        items: others.map((s) => DropdownMenuItem(value: s.player.id, child: Text(s.player.name, overflow: TextOverflow.ellipsis))).toList(),
        onChanged: (id) => setState(() => _comparePlayerId = id),
      ),
      if (selected != null) ...[
        const SizedBox(height: 20),
        Row(children: [
          Expanded(child: _compareIdentity(stats, scheme.primary)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('VS', style: TextStyle(fontWeight: FontWeight.w900, color: scheme.onSurfaceVariant))),
          Expanded(child: _compareIdentity(selected, scheme.tertiary)),
        ]),
        const SizedBox(height: 14),
        _compareMetric('Reyting', stats.player.rating, selected.player.rating, decimals: 1),
        _compareMetric('Maç', stats.matches, selected.matches),
        _compareMetric('Gol', stats.goals, selected.goals),
        _compareMetric('Asist', stats.assists, selected.assists),
        _compareMetric('Galibiyet sayısı', stats.wins, selected.wins),
        _compareMetric('Gol / maç', stats.matches == 0 ? 0 : stats.goals / stats.matches, selected.matches == 0 ? 0 : selected.goals / selected.matches, decimals: 2),
        _compareMetric('Asist / maç', stats.matches == 0 ? 0 : stats.assists / stats.matches, selected.matches == 0 ? 0 : selected.assists / selected.matches, decimals: 2),
        _compareMetric('Galibiyet', stats.winRate, selected.winRate, suffix: '%'),
        _compareMetric('MVP', stats.mvpAwards, selected.mvpAwards),
      ] else if (others.isNotEmpty) ...[
        const SizedBox(height: 12),
        const Text('Karşılaştırma için bir oyuncu seç.'),
      ],
    ]);
  }

  Widget _statPanel(IconData icon, String title, String subtitle, List<Widget> children) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(context.isCompact ? 14 : 22),
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: scheme.outlineVariant.withValues(alpha: .55))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: scheme.onPrimaryContainer)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ])),
        ]),
        const SizedBox(height: 18),
        ...children,
      ]),
    );
  }

  Widget _miniStat(String label, String value, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: scheme.surfaceContainerHighest.withValues(alpha: .4), borderRadius: BorderRadius.circular(14)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: scheme.primary, size: 20),
      const SizedBox(height: 8),
      Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ]));
  }

  Widget _compareIdentity(PlayerStatistics stats, Color color) {
    return Column(children: [
      CircleAvatar(radius: 24, backgroundColor: color.withValues(alpha: .14), child: Text(stats.player.name.isEmpty ? '?' : stats.player.name[0].toUpperCase(), style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 20))),
      const SizedBox(height: 7),
      Text(stats.player.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
    ]);
  }

  Widget _compareMetric(String label, num left, num right, {int decimals = 0, String suffix = ''}) {
    final scheme = Theme.of(context).colorScheme;
    final max = left > right ? left : right;
    Widget bar(num value, Color color) => Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(minHeight: 7, value: max == 0 ? 0.0 : (value / max).clamp(0.0, 1.0).toDouble(), color: color, backgroundColor: scheme.surfaceContainerHighest)));
    return Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(children: [
      Row(children: [
        Expanded(child: Text('${left.toStringAsFixed(decimals)}$suffix', style: TextStyle(fontWeight: FontWeight.w900, color: scheme.primary))),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Expanded(child: Text('${right.toStringAsFixed(decimals)}$suffix', textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.w900, color: scheme.tertiary))),
      ]),
      const SizedBox(height: 5),
      Row(children: [bar(left, scheme.primary), const SizedBox(width: 10), bar(right, scheme.tertiary)]),
    ]));
  }

  Widget _achievementPanel(PlayerStatistics stats, List<PlayerStatistics> all) {
    final history = widget.controller.matchesForPlayer(stats.player.id).where((m) => m.isCompleted).toList().reversed;
    int hatTricks = 0, streak = 0, bestStreak = 0;
    for (final m in history) {
      if (m.goalsForPlayer(stats.player.id) >= 3) hatTricks++;
      streak = m.playerWasWinner(stats.player.id) ? streak + 1 : 0;
      if (streak > bestStreak) bestStreak = streak;
    }
    final finalizedMvp = widget.controller.matchesForPlayer(stats.player.id).where((m) => m.isCompleted && m.mvpFinalized && m.playerWasMvp(stats.player.id)).length;
    final badges = <(String, bool, String)>[
      ('Hat-trick', hatTricks > 0, '$hatTricks maç'),
      ('Gol kralı', stats.goals > 0 && all.every((s) => s.goals <= stats.goals), '${stats.goals} gol'),
      ('Asist kralı', stats.assists > 0 && all.every((s) => s.assists <= stats.assists), '${stats.assists} asist'),
      ('MVP kralı', stats.mvpAwards > 0 && all.every((s) => s.mvpAwards <= stats.mvpAwards), '${stats.mvpAwards} MVP'),
      for (final n in [10,25,50,100]) ('$n maç', stats.matches >= n, '${stats.matches}/$n'),
      ('Galibiyet serisi', bestStreak >= 3, '$bestStreak/3'),
      ('İlk MVP', finalizedMvp >= 1, '$finalizedMvp/1'),
      ('Gol makinesi', stats.goals >= 10, '${stats.goals}/10'),
      ('Asist ustası', stats.assists >= 10, '${stats.assists}/10'),
    ];
    final scheme = Theme.of(context).colorScheme;
    final earned = badges.where((b) => b.$2).length;
    const symbols = ['⚽', '♛', '➜', '★', '10', '25', '50', '100', '↗', '🏆', '⚽', '➜'];
    final colors = [Colors.green, Colors.amber.shade800, Colors.blue, Colors.deepPurple, Colors.brown, Colors.blueGrey, Colors.amber.shade800, Colors.teal, Colors.deepOrange, Colors.amber.shade800, Colors.green, Colors.blue];
    return _statPanel(Icons.workspace_premium_outlined, 'Başarılar ve rozetler', '$earned / ${badges.length} rozet kazanıldı', [
      ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: earned / badges.length, minHeight: 8, backgroundColor: scheme.surfaceContainerHighest)),
      const SizedBox(height: 18),
      LayoutBuilder(builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900 ? 4 : constraints.maxWidth >= 560 ? 3 : constraints.maxWidth >= 280 ? 2 : 1;
        final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(spacing: 10, runSpacing: 10, children: List.generate(badges.length, (i) {
          final b = badges[i];
          final color = b.$2 ? colors[i] : scheme.onSurfaceVariant;
          final progress = i >= 4 && i <= 7 ? (stats.matches / [10, 25, 50, 100][i - 4]).clamp(0.0, 1.0).toDouble() : i == 8 ? (bestStreak / 3).clamp(0.0, 1.0).toDouble() : i == 9 ? finalizedMvp.clamp(0, 1).toDouble() : i == 10 ? (stats.goals / 10).clamp(0.0, 1.0).toDouble() : i == 11 ? (stats.assists / 10).clamp(0.0, 1.0).toDouble() : null;
          return SizedBox(width: width, child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: b.$2 ? color.withValues(alpha: .09) : scheme.surfaceContainerHighest.withValues(alpha: .24), borderRadius: BorderRadius.circular(16), border: Border.all(color: b.$2 ? color.withValues(alpha: .55) : scheme.outlineVariant)),
            child: Column(children: [
              Align(alignment: Alignment.centerRight, child: Icon(b.$2 ? Icons.check_circle : Icons.lock_outline, size: 16, color: b.$2 ? color : scheme.onSurfaceVariant)),
              CircleAvatar(radius: 25, backgroundColor: color.withValues(alpha: .14), child: Text(symbols[i], style: TextStyle(color: color, fontSize: 23, fontWeight: FontWeight.w900))),
              const SizedBox(height: 10),
              Text(b.$1, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(b.$3, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              if (progress != null) ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: progress, minHeight: 5, backgroundColor: scheme.surfaceContainerHighest, color: color)) else const SizedBox(height: 5),
              const SizedBox(height: 6),
              Text(b.$2 ? 'Kazanıldı' : 'Kilitli', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
            ]),
          ));
        }));
      }),
    ]);
  }

  Widget _performancePanel(int playerId) {
    final scheme = Theme.of(context).colorScheme;
    final recent = widget.controller.matchesForPlayer(playerId)
        .where((match) => match.isCompleted)
        .take(_historyLimit)
        .toList()
        .reversed
        .toList();
    final best = widget.controller.bestPerformanceMatchForPlayer(playerId);
    final streak = widget.controller.currentWinStreakForPlayer(playerId);
    final recentGoals = recent.fold<int>(0, (sum, m) => sum + m.goalsForPlayer(playerId));
    final recentAssists = recent.fold<int>(0, (sum, m) => sum + m.assistsForPlayer(playerId));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text('Performans • Son $_historyLimit Maç', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 6, children: [for (final n in [5, 10, 20]) ChoiceChip(label: Text('Son $n'), selected: _historyLimit == n, onSelected: (_) => setState(() => _historyLimit = n))]),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _summaryPill('Seri', '$streak G', Icons.local_fire_department_outlined),
              _summaryPill('Gol', '$recentGoals', Icons.sports_soccer),
              _summaryPill('Asist', '$recentAssists', Icons.assistant_direction_outlined),
              if (best != null)
                _summaryPill(
                  'En iyi maç',
                  widget.controller.performanceRatingForMatch(playerId, best).toStringAsFixed(1),
                  Icons.star_outline,
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (recent.isEmpty)
            const Text('Performans trendi için tamamlanmış maç gerekli.')
          else ...[
            Semantics(label: 'Son maçların form puanları: ${recent.map((m) => widget.controller.performanceRatingForMatch(playerId, m).toStringAsFixed(1)).join(', ')}', child: SizedBox(height: 100, width: double.infinity, child: CustomPaint(painter: _FormTrendPainter(recent.map((m) => widget.controller.performanceRatingForMatch(playerId, m)).toList(), scheme.primary, scheme.outlineVariant)))),
            const SizedBox(height: 12),
            const Text('Gol ve asist katkısı · maç başına', style: TextStyle(fontWeight: FontWeight.w800)),
            Wrap(spacing: 12, children: [Text('● Gol', style: TextStyle(color: scheme.primary)), Text('● Asist', style: TextStyle(color: scheme.tertiary))]),
            const SizedBox(height: 6),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final m in recent) _contributionColumn(m, playerId, recent),
            ])),
            const SizedBox(height: 12),
            ...recent.map((match) {
              final rating = widget.controller.performanceRatingForMatch(playerId, match);
              final won = match.playerWasWinner(playerId);
              final lost = match.playerWasLoser(playerId);
              final result = won ? 'G' : lost ? 'M' : 'B';
              final resultColor = won ? Colors.green : lost ? scheme.error : Colors.orange;
              return Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Row(
                  children: [
                    SizedBox(
                      width: 78,
                      child: Text(
                        _date(match.playedAt),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    Container(
                      width: 27,
                      height: 27,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: resultColor.withValues(alpha: .12),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        result,
                        style: TextStyle(color: resultColor, fontWeight: FontWeight.w900),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          minHeight: 9,
                          value: (rating / 5).clamp(0.0, 1.0).toDouble(),
                          color: scheme.primary,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 34,
                      child: Text(
                        rating.toStringAsFixed(1),
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '⚽${match.goalsForPlayer(playerId)}  🅰${match.assistsForPlayer(playerId)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _contributionColumn(MatchRecord m, int id, List<MatchRecord> recent) {
    final scheme = Theme.of(context).colorScheme;
    final maxValue = recent.fold<int>(1, (v, game) {
      final g = game.goalsForPlayer(id), a = game.assistsForPlayer(id);
      return [v, g, a].reduce((x, y) => x > y ? x : y);
    });
    Widget bar(int value, Color color) => Column(mainAxisAlignment: MainAxisAlignment.end, children: [
      Text('$value', style: const TextStyle(fontSize: 11)),
      Container(width: 12, height: 70 * value / maxValue + 2, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
    ]);
    return Semantics(label: '${_date(m.playedAt)}: ${m.goalsForPlayer(id)} gol, ${m.assistsForPlayer(id)} asist', child: SizedBox(width: 58, child: Column(children: [
      SizedBox(height: 94, child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [bar(m.goalsForPlayer(id), scheme.primary), const SizedBox(width: 4), bar(m.assistsForPlayer(id), scheme.tertiary)])),
      const SizedBox(height: 4), Text(_date(m.playedAt).substring(0, 5), style: const TextStyle(fontSize: 10)),
    ])));
  }

  Widget _summaryPill(String label, String value, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: .35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: scheme.primary),
          const SizedBox(width: 5),
          Text('$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  Widget _ratingPill(String label, double value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .28)),
      ),
      child: Text(
        '$label ${value.toStringAsFixed(1)}',
        style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 12),
      ),
    );
  }

  Widget _metric(String title, String value, IconData icon, double width) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: .55)),
        ),
        child: Row(
          children: [
            Icon(icon, color: scheme.primary),
            const SizedBox(width: 9),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                Text(title, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeaderboards(List<PlayerStatistics> stats) {
    if (stats.isEmpty) return const Center(child: Text('Henüz liderlik verisi yok.'));

    List<PlayerStatistics> top(num Function(PlayerStatistics) value, {int minMatches = 0}) {
      final copy = stats.where((item) => item.matches >= minMatches).toList();
      copy.sort((a, b) {
        final av = value(a);
        final bv = value(b);
        return bv.compareTo(av);
      });
      return copy.take(5).toList();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth >= 780 ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
        final boards = <Widget>[
          _board('⚽ Gol Krallığı', top((s) => s.goals), (s) => '${s.goals} gol', width),
          _board('🎯 Asist Krallığı', top((s) => s.assists), (s) => '${s.assists} asist', width),
          _board('🔥 Gol + Asist', top((s) => s.goalContributions), (s) => '${s.goalContributions} G+A', width),
          _board('🏆 En Çok Galibiyet', top((s) => s.wins), (s) => '${s.wins} galibiyet', width),
          _board('💪 En Çok Maç', top((s) => s.matches), (s) => '${s.matches} maç', width),
          _board('📈 Kazanma Oranı', top((s) => s.winRate, minMatches: 3), (s) => '%${s.winRate.round()}', width),
          _board('👑 En Çok MVP', top((s) => s.mvpAwards), (s) => '${s.mvpAwards} MVP', width),
          _board('🔥 Güncel Form', top((s) => s.formRating, minMatches: 1), (s) => s.formRating.toStringAsFixed(1), width),
        ];
        return Wrap(spacing: 12, runSpacing: 12, children: boards);
      },
    );
  }

  Widget _board(
    String title,
    List<PlayerStatistics> data,
    String Function(PlayerStatistics) value,
    double width,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: .55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            if (data.isEmpty)
              const Text('Yeterli veri yok.')
            else
              for (int i = 0; i < data.length; i++)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(radius: 16, child: Text('${i + 1}')),
                  title: Text(data[i].player.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                  trailing: Text(value(data[i]), style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w900)),
                ),
          ],
        ),
      ),
    );
  }
}


class _FormTrendPainter extends CustomPainter {
  final List<double> values;
  final Color color, gridColor;
  _FormTrendPainter(this.values, this.color, this.gridColor);
  @override
  void paint(Canvas canvas, Size size) {
    const pad = 10.0;
    final height = size.height - 2 * pad;
    final width = size.width - 2 * pad;
    for (var i = 0; i <= 5; i++) {
      final y = pad + height * i / 5;
      canvas.drawLine(Offset(pad, y), Offset(pad + width, y), Paint()..color = gridColor);
    }
    final points = List.generate(values.length, (i) => Offset(values.length == 1 ? size.width / 2 : pad + width * i / (values.length - 1), pad + height * (1 - values[i].clamp(0.0, 5.0).toDouble() / 5)));
    final line = Paint()..color = color..strokeWidth = 2.5..strokeCap = StrokeCap.round;
    for (var i = 1; i < points.length; i++) { canvas.drawLine(points[i-1], points[i], line); }
    for (final point in points) { canvas.drawCircle(point, 4, Paint()..color = color); }
  }
  @override
  bool shouldRepaint(covariant _FormTrendPainter oldDelegate) => true;
}
