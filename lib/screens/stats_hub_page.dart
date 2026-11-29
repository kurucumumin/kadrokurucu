import 'package:flutter/material.dart';

import '../models/match_record.dart';
import '../models/position.dart';
import '../services/app_controller.dart';
import '../ui/responsive.dart';

class StatsHubPage extends StatefulWidget {
  final AppController controller;

  const StatsHubPage({super.key, required this.controller});

  @override
  State<StatsHubPage> createState() => _StatsHubPageState();
}

class _StatsHubPageState extends State<StatsHubPage> {
  bool _leaderboards = false;
  int? _viewPlayerId;

  String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}.${value.month.toString().padLeft(2, '0')}.${value.year}';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final stats = widget.controller.statistics();
        final selected = widget.controller.selectedPlayerId;
        final effectiveId = selected ?? _viewPlayerId ?? (stats.isEmpty ? null : stats.first.player.id);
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
                    child: SegmentedButton<bool>(
                      showSelectedIcon: !context.isCompact,
                      segments: [
                        ButtonSegment(
                          value: false,
                          icon: const Icon(Icons.person_outline),
                          label: Text(context.isCompact ? 'Profil' : 'Oyuncu Profili'),
                        ),
                        const ButtonSegment(
                          value: true,
                          icon: Icon(Icons.emoji_events_outlined),
                          label: Text('Liderlik'),
                        ),
                      ],
                      selected: {_leaderboards},
                      onSelectionChanged: (value) => setState(() => _leaderboards = value.first),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_leaderboards)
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
        border: Border.all(color: scheme.outlineVariant.withOpacity(.55)),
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
    if (player == null) return const SizedBox.shrink();
    final matches = widget.controller.matchesForPlayer(player.id).where((match) => match.isCompleted).take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (authenticatedPlayerId == null) ...[
          DropdownButtonFormField<int>(
            value: player.id,
            decoration: const InputDecoration(
              labelText: 'Profilini görüntüle',
              prefixIcon: Icon(Icons.person_search_outlined),
            ),
            items: allStats
                .map((item) => DropdownMenuItem(value: item.player.id, child: Text(item.player.name)))
                .toList(),
            onChanged: (value) => setState(() => _viewPlayerId = value),
          ),
          const SizedBox(height: 14),
        ],
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(context.isCompact ? 16 : 22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [scheme.primaryContainer, scheme.secondaryContainer.withOpacity(.65)],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final avatar = CircleAvatar(
                radius: 38,
                backgroundColor: scheme.primary,
                child: Text(
                  player.name.isEmpty ? '?' : player.name[0].toUpperCase(),
                  style: TextStyle(color: scheme.onPrimary, fontSize: 28, fontWeight: FontWeight.w900),
                ),
              );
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
                      _ratingPill('Form', stats!.formRating, scheme.tertiary),
                      _ratingPill('Denge', stats.effectiveRating, scheme.secondary),
                    ],
                  ),
                  if (authenticatedPlayerId == player.id) ...[
                    const SizedBox(height: 8),
                    const Chip(
                      avatar: Icon(Icons.verified_outlined, size: 17),
                      label: Text('Senin profilin'),
                      visualDensity: VisualDensity.compact,
                    ),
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
                _metric('Maç', '${stats!.matches}', Icons.sports_soccer_outlined, width),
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
        _performancePanel(player.id),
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
            final marker = !complete ? 'P' : won ? 'W' : lost ? 'L' : 'D';
            final color = !complete ? scheme.outline : won ? Colors.green : lost ? scheme.error : Colors.orange;
            return Card(
              margin: const EdgeInsets.only(bottom: 7),
              child: ListTile(
                leading: CircleAvatar(backgroundColor: color.withOpacity(.15), child: Text(marker, style: TextStyle(color: color, fontWeight: FontWeight.w900))),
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

  Widget _performancePanel(int playerId) {
    final scheme = Theme.of(context).colorScheme;
    final recent = widget.controller.matchesForPlayer(playerId)
        .where((match) => match.isCompleted)
        .take(10)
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
        border: Border.all(color: scheme.outlineVariant.withOpacity(.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart, color: scheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Performans • Son 10 Maç',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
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
          else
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
                        color: resultColor.withOpacity(.12),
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
                          value: rating / 5,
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
      ),
    );
  }

  Widget _summaryPill(String label, String value, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withOpacity(.35),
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
        color: color.withOpacity(.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(.28)),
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
          border: Border.all(color: scheme.outlineVariant.withOpacity(.55)),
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
          border: Border.all(color: scheme.outlineVariant.withOpacity(.55)),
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

