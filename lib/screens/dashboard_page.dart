import '../models/match_atmosphere.dart';
import 'dart:async';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/material.dart';

import '../models/attendance.dart';
import '../models/match_record.dart';
import '../models/match_day_summary.dart';
import '../services/app_controller.dart';
import '../ui/responsive.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.controller,
    required this.onOpenMatch, required this.onNavigate, required this.onAccount});
  final AppController controller;
  final ValueChanged<String> onOpenMatch;
  final ValueChanged<int> onNavigate;
  final VoidCallback onAccount;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool _busy = false;
  bool _refreshing = false;
  bool _reminding = false;
  final Set<String> _reminded = {};
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }
  @override
  void dispose() { _clock?.cancel(); super.dispose(); }

  Future<void> _remind(MatchRecord match) async {
    if (_reminding || !c.isAuthenticated || !c.canManageMatches || !c.cloudEnabled) return;
    if (!MatchDaySummary(match).needsReminder || match.playedAt.isBefore(DateTime.now())) return;
    final approved = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Katılım hatırlatması'),
      content: const Text('Mevcut bildirim sistemi, maç için cevap vermemiş veya Belirsiz seçmiş bağlı oyuncu hesaplarına uygulama içi bildirim gönderir. Aynı maçta tekrar bildirim oluşturmaz.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Gönder'))],
    ));
    if (approved != true || !mounted || _reminding) return;
    setState(() => _reminding = true);
    try {
      final count = await c.sendAttendanceReminder(match);
      if (!mounted) return;
      setState(() => _reminded.add(match.id));
      _message(count > 0 ? '$count kişiye katılım bildirimi gönderildi.' : 'Yeni hatırlatma kaydı oluşturulmadı.');
    } catch (_) {
      if (mounted) _message('Hatırlatma gönderilemedi. Tekrar dene.');
    } finally { if (mounted) setState(() => _reminding = false); }
  }

  Future<void> _share(MatchRecord match) async {
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(ShareParams(
        text: '${match.title} • ${_date(match.playedAt)}\n${match.venue}\nKatılımını KadroKurucu üzerinden bildir: https://kadrokurucu.com/',
        sharePositionOrigin: box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size,
      ));
    } catch (_) { if (mounted) _message('Paylaşım açılamadı.'); }
  }

  String _remaining(DateTime date) {
    final d = date.difference(DateTime.now());
    if (d.isNegative) return 'Başlama saati geldi';
    if (d.inDays > 0) return '${d.inDays} gün ${d.inHours % 24} saat kaldı';
    if (d.inHours > 0) return '${d.inHours} saat ${d.inMinutes % 60} dk kaldı';
    return '${d.inMinutes} dk kaldı';
  }
  AppController get c => widget.controller;

  String _date(DateTime value) {
    final d = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} • ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _refresh() async {
    if (_refreshing || _busy || !c.cloudEnabled || c.initialCloudSyncInProgress) return;
    setState(() => _refreshing = true);
    try {
      await c.refreshFromRemote();
    } catch (_) {
      if (mounted) _message('Bağlantı kurulamadı. Daha sonra tekrar dene.');
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _attendance(MatchRecord match, AttendanceStatus? status) async {
    if (_busy || _refreshing) return;
    setState(() => _busy = true);
    try {
      await c.setAttendance(match, status);
      if (mounted) _message(status == null ? 'Katılım cevabın kaldırıldı.' : 'Katılım durumun kaydedildi: ${status.label}');
    } catch (_) {
      if (mounted) _message('Katılım kaydedilemedi. Bağlantını kontrol edip tekrar dene.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final player = c.selectedPlayer;
    final completed = c.matches.where((m) => m.isCompleted).toList()
      ..sort((a,b) => b.playedAt.compareTo(a.playedAt));
    final pending = c.matches.where((m) => !m.isCompleted).toList()
      ..sort((a,b) => a.playedAt.compareTo(b.playedAt));
    final live = pending.where((m) => m.isLive || m.isLivePaused).firstOrNull;
    final upcoming = live ?? pending.where((m) => !m.playedAt.isBefore(DateTime.now())).firstOrNull;
    final votes = completed.where((m) => m.mvpVotingOpen).toList();
    final personal = player == null ? <MatchRecord>[] : completed.where((m) => m.containsPlayer(player.id)).toList();
    final last = completed.firstOrNull;
    return ResponsivePage(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 12, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(player == null ? 'Maça hazır mısın?' : 'Merhaba, ${player.name.split(' ').first}!', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            Text(c.canManageMatches ? 'Maçlarını ve kadrolarını yönet.' : 'Maçlarını, oylarını ve performansını takip et.', style: theme.textTheme.bodyMedium),
          ]),
          if (c.canManageMatches) FilledButton.icon(onPressed: () => widget.onNavigate(1), icon: const Icon(Icons.add), label: const Text('Kadro oluştur')),
        ]),
        const SizedBox(height: 20),
        if (!c.initialCloudSyncComplete || _refreshing) ...[
          const LinearProgressIndicator(), const SizedBox(height: 8),
          const Text('Güncel bilgiler yükleniyor…'), const SizedBox(height: 12),
        ],
        if (c.syncError != null) ...[
          AdaptiveSection(color: scheme.errorContainer, child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 8, children: [
            Icon(Icons.cloud_off_outlined, color: scheme.onErrorContainer),
            Text(c.cloudEnabled ? 'Bağlantı sorunu var. Kayıtlı bilgiler gösteriliyor.' : 'Bulut bağlantısı yapılandırılmamış.', style: TextStyle(color: scheme.onErrorContainer)),
            if (c.cloudEnabled) TextButton(onPressed: _refreshing ? null : _refresh, child: const Text('Tekrar dene')),
          ])), const SizedBox(height: 16),
        ],
        if (upcoming != null) _upcoming(upcoming) else AdaptiveSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.event_available_outlined, size: 32, color: scheme.primary), const SizedBox(height: 8),
          Text('Yaklaşan maç yok', style: theme.textTheme.titleLarge),
          const Text('Yeni maç planlandığında burada görünecek.'), const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => widget.onNavigate(3), icon: const Icon(Icons.calendar_month_outlined), label: Text(c.canManageMatches ? 'Maçları yönet' : 'Maçları incele')),
        ])),
        const SizedBox(height: 20),
        if (votes.isNotEmpty) ...[
          Text('Açık MVP oylamaları', style: theme.textTheme.titleLarge), const SizedBox(height: 8),
          for (final match in votes) Card(child: ListTile(leading: Icon(Icons.emoji_events_outlined, color: scheme.primary), title: Text(match.title), subtitle: Text('${match.mvpVoteCount} oy • ${c.myMvpVoteForMatch(match.id) == null ? 'Oyun bekleniyor' : 'Oy verdin'}'), trailing: const Icon(Icons.chevron_right), onTap: () => widget.onOpenMatch(match.id))),
          const SizedBox(height: 20),
        ],
        Text('Performansım', style: theme.textTheme.titleLarge), const SizedBox(height: 8),
        if (player == null) AdaptiveSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Kişisel istatistiklerini görmek için oyuncu profilini bağla.'), const SizedBox(height: 8),
          OutlinedButton(onPressed: widget.onAccount, child: const Text('Hesabım')),
        ])) else ...[
          LayoutBuilder(builder: (context, constraints) {
            final count = constraints.maxWidth >= 620 && MediaQuery.textScalerOf(context).scale(1) <= 1.3 ? 4 : 2;
            final width = (constraints.maxWidth - (count - 1) * 10) / count;
            final id = player.id;
            final stats = <(IconData, String, String)>[
              (Icons.sports_soccer, '${personal.length}', 'Maç'),
              (Icons.sports_soccer, '${personal.fold<int>(0,(n,m) => n + m.goalsForPlayer(id))}', 'Gol'),
              (Icons.assistant, '${personal.fold<int>(0,(n,m) => n + m.assistsForPlayer(id))}', 'Asist'),
              (Icons.emoji_events_outlined, '${personal.where((m) => !m.mvpVotingOpen && m.playerWasMvp(id)).length}', 'MVP'),
            ];
            return Wrap(spacing: 10, runSpacing: 10, children: [for (final s in stats) SizedBox(width: width, child: AdaptiveSection(child: Column(children: [Icon(s.$1,color: scheme.primary), const SizedBox(height: 8), Text(s.$2,style: theme.textTheme.headlineSmall), Text(s.$3)])))]);
          }),
          Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => widget.onNavigate(4), icon: const Icon(Icons.insights), label: const Text('Tüm istatistikler'))),
        ],
        const SizedBox(height: 16), Text('Son maç', style: theme.textTheme.titleLarge), const SizedBox(height: 8),
        if (last == null) const AdaptiveSection(child: Text('Henüz tamamlanmış maç yok.')) else AdaptiveSection(child: Column(children: [
          Text(last.title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          Text(_date(last.playedAt)), const SizedBox(height: 14),
          Row(children: [const Expanded(child: Text('Takım A',textAlign: TextAlign.center)), Text('${last.scoreA} : ${last.scoreB}', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)), const Expanded(child: Text('Takım B',textAlign: TextAlign.center))]),
          const SizedBox(height: 10), OutlinedButton(onPressed: () => widget.onOpenMatch(last.id), child: const Text('Maç detayları')),
        ])),
      ]),
    );
  }

  Widget _statusChip(IconData icon, String label, int count) => Chip(avatar: Icon(icon, size: 17), label: Text('$label: $count'));

  Widget _upcoming(MatchRecord match) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = MatchDaySummary(match);
    final count = summary.confirmed;
    final capacity = summary.capacity;
    final live = match.isLive || match.isLivePaused;
    final current = match.attendanceByPlayerId[c.selectedPlayerId];
    return AdaptiveSection(color: scheme.primaryContainer, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(match.isLive ? 'CANLI MAÇ' : match.isLivePaused ? 'MAÇ DURAKLATILDI' : 'SIRADAKİ MAÇ', style: theme.textTheme.labelLarge?.copyWith(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8), Text(match.title, style: theme.textTheme.headlineSmall?.copyWith(color: scheme.onPrimaryContainer,fontWeight: FontWeight.w900)),
      const SizedBox(height: 8), Text(_date(match.playedAt), style: TextStyle(color: scheme.onPrimaryContainer)),
      if (match.venue.isNotEmpty) Text(match.venue, style: TextStyle(color: scheme.onPrimaryContainer)),
      if (atmosphereLabel(match.weatherCondition, match.temperatureC).isNotEmpty)
        Text('Atmosfer: ${atmosphereLabel(match.weatherCondition, match.temperatureC)}', style: TextStyle(color: scheme.onPrimaryContainer)),
      const SizedBox(height: 12),
      if (live) ...[
        Center(child: Text('${match.scoreA} : ${match.scoreB}', style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w900, color: scheme.onPrimaryContainer))),
        const Center(child: Text('Son alınan skor')),
        TextButton.icon(onPressed: c.cloudEnabled && !_refreshing ? _refresh : null, icon: const Icon(Icons.refresh), label: const Text('Skoru yenile')),
      ] else ...[
        Chip(avatar: const Icon(Icons.schedule, size: 18), label: Text(_remaining(match.playedAt))),
        const SizedBox(height: 8), Text('$count / $capacity katılım onayı (kadro)', style: TextStyle(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6), LinearProgressIndicator(value: capacity == 0 ? 0.0 : (count / capacity).clamp(0.0, 1.0).toDouble(), semanticsLabel: 'Katılım durumu'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _statusChip(Icons.check_circle_outline, 'Geliyor', count),
          _statusChip(Icons.help_outline, 'Belirsiz', summary.uncertain),
          _statusChip(Icons.cancel_outlined, 'Gelmiyor', summary.absent),
          _statusChip(Icons.hourglass_empty, 'Cevap yok', summary.unanswered),
        ]),
        if (summary.missingConfirmations > 0) ...[
          const SizedBox(height: 10),
          Text('${summary.missingConfirmations} kadro yeri için katılım onayı eksik${summary.emptySlots > 0 ? ' · ${summary.emptySlots} boş yer' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
        if (summary.reserveConfirmed > 0) Text('${summary.reserveConfirmed} kadro dışı oyuncu geliyor.${c.isAuthenticated && c.canManageMatches ? ' Maç detaylarından kadroya ekleyebilirsin.' : ''}'),
        if (c.isAuthenticated && c.canManageMatches && c.cloudEnabled && summary.needsReminder && !match.playedAt.isBefore(DateTime.now()))
          OutlinedButton.icon(onPressed: _reminding || _reminded.contains(match.id) ? null : () => _remind(match), icon: const Icon(Icons.notifications_active_outlined), label: Text(_reminded.contains(match.id) ? 'Hatırlatma işlendi' : 'Katılım hatırlatması gönder')),
      ],
      const SizedBox(height: 12),
      if (c.isAuthenticated && c.selectedPlayer?.footballEnabled == true && !match.isLive && !match.isLivePaused) ...[
        Text(current == null ? 'Katılımını bildir' : 'Katılımın: ${current.label}', style: TextStyle(color: scheme.onPrimaryContainer)),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final status in AttendanceStatus.values) ChoiceChip(label: Text(status.label), selected: current == status, onSelected: _busy || _refreshing ? null : (selected) { _attendance(match, selected ? status : null); })]),
        if (_busy) const LinearProgressIndicator(),
      ],
      const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: () => widget.onOpenMatch(match.id), icon: const Icon(Icons.arrow_forward), label: const Text('Maç detayları')),
        OutlinedButton.icon(onPressed: () => _share(match), icon: const Icon(Icons.share_outlined), label: const Text('Maçı paylaş')),
      ]),
    ]));
  }
}
