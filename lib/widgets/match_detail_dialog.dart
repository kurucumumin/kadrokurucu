import '../models/match_atmosphere.dart';
import 'match_prediction_card.dart';
import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/attendance.dart';
import '../models/match_event.dart';
import '../models/match_live_status.dart';
import '../models/match_record.dart';
import '../models/player.dart';
import '../models/position.dart';
import '../services/app_controller.dart';
import '../services/team_generator.dart';
import '../models/formation.dart';
import '../models/team_size.dart';
import 'rename_match_dialog.dart';
import '../services/video_probe.dart';
import 'goal_video_dialog.dart';
import 'football_mvp_admin_dialog.dart';
import 'legal_consent.dart';
import 'match_timeline.dart';
import 'social_card_dialog.dart';

class MatchDetailDialog extends StatefulWidget {
  final AppController controller;
  final String matchId;
  final Future<void> Function(MatchRecord match) onEditResult;

  const MatchDetailDialog({
    super.key,
    required this.controller,
    required this.matchId,
    required this.onEditResult,
  });

  @override
  State<MatchDetailDialog> createState() => _MatchDetailDialogState();
}

class _MatchDetailDialogState extends State<MatchDetailDialog> {
  AppController get controller => widget.controller;
  String get matchId => widget.matchId;
  Future<void> Function(MatchRecord match) get onEditResult => widget.onEditResult;
  Timer? _timer;
  DateTime? _lastRefresh;
  bool _refreshing = false;
  bool? _previousOpen;

  @override
  void initState() {
    super.initState();
    _previousOpen = _findMatch()?.mvpVotingOpen;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final match = _findMatch();
      if (!mounted || match == null) return;
      final open = match.mvpVotingOpen;
      if (_previousOpen != open) {
        setState(() => _previousOpen = open);
      }
      if (match.mvpResultPending && controller.cloudEnabled &&
          !_refreshing && (_lastRefresh == null || DateTime.now().difference(_lastRefresh!) >= const Duration(seconds: 65))) {
        unawaited(_refreshVoting(silent: true));
      }
    });
  }

  Future<void> _refreshVoting({bool silent = false}) async {
    if (_refreshing || !controller.cloudEnabled) return;
    setState(() => _refreshing = true);
    _lastRefresh = DateTime.now();
    try {
      await controller.refreshFromRemote();
    } catch (_) {
      if (mounted && !silent) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Oylama güncellenemedi. Tekrar dene.')));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  MatchRecord? _findMatch() {
    for (final match in controller.matches) {
      if (match.id == matchId) return match;
    }
    return null;
  }

  String _dateTime(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}.${value.month.toString().padLeft(2, '0')}.${value.year} • ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final match = _findMatch();
        if (match == null) {
          return const Dialog(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Maç kaydı bulunamadı.'),
            ),
          );
        }

        final screen = MediaQuery.sizeOf(context);
        final compact = screen.width < 600;
        final content = _content(context, match, compact);
        if (compact) {
          return Dialog.fullscreen(
            child: SafeArea(child: content),
          );
        }

        final width = screen.width < 880 ? screen.width - 28 : 840.0;
        final height = screen.height < 820 ? screen.height - 28 : 780.0;
        return Dialog(
          insetPadding: const EdgeInsets.all(14),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(width: width, height: height, child: content),
        );
      },
    );
  }

  Future<void> _playGoalVideo(BuildContext context, MatchRecord match, MatchEvent event) async {
    final path = event.videoPath;
    if (path == null || path.isEmpty) return;
    try {
      final url = await controller.goalVideoSignedUrl(path);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => GoalVideoDialog(
          url: url,
          title: "${event.minute ?? '?'}' ${event.playerName}",
          onReport: controller.isAuthenticated
              ? (reason) => controller.reportGoalVideo(match: match, event: event, reason: reason)
              : null,
          onBlockUploader: controller.isAuthenticated
              ? () => controller.blockGoalVideoUploader(event)
              : null,
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Video açılamadı: $message')),
      );
    }
  }

  Future<void> _attachGoalVideo(
    BuildContext context,
    MatchRecord match,
    MatchEvent event,
  ) async {
    try {
      if (!await ensureUgcTermsAccepted(context, controller)) return;
      final file = await FilePicker.pickFile(
  type: FileType.video,
);

if (file == null || !context.mounted) return;

final fileSize = await file.length();
if (!context.mounted) return;

if (fileSize > 25 * 1024 * 1024) {
  throw StateError('Gol videosu en fazla 25 MB olabilir.');
}

final bytes = await file.readAsBytes();
if (!context.mounted) return;

if (bytes.isEmpty) {
  throw StateError('Video dosyası okunamadı.');
}

if (bytes.length > 25 * 1024 * 1024) {
  throw StateError('Gol videosu en fazla 25 MB olabilir.');
}

final duration = await probeVideoDuration(file.xFile.path);
      final durationSeconds = (duration.inMilliseconds / 1000).ceil();
      if (durationSeconds < 1 || durationSeconds > 10) {
        throw StateError('Gol videosu en fazla 10 saniye olabilir.');
      }
      await controller.attachGoalVideo(
        match: match,
        event: event,
        bytes: bytes,
        fileName: file.name,
        durationSeconds: durationSeconds,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gol videosu eklendi.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  Widget _content(BuildContext context, MatchRecord match, bool compact) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(compact ? 14 : 18, 12, 8, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.sports_soccer, color: scheme.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      match.title,
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      match.isCompleted ? 'Tamamlandı' : 'Skor bekliyor',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: match.isCompleted
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ],
                ),
              ),
              if (controller.canManageMatches) IconButton(tooltip: 'Maç adını değiştir', onPressed: _renaming ? null : () => _rename(context, match), icon: const Icon(Icons.edit_outlined)),
              IconButton(
                onPressed: () => Navigator.pop(context),
                tooltip: 'Kapat',
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: scheme.outlineVariant),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              compact ? 12 : 18,
              14,
              compact ? 12 : 18,
              20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    _metaChip(
                      context,
                      Icons.schedule_outlined,
                      _dateTime(match.playedAt),
                    ),
                    if (match.venue.isNotEmpty)
                      _metaChip(
                        context,
                        Icons.stadium_outlined,
                        match.venue,
                      ),
                    if (atmosphereLabel(match.weatherCondition, match.temperatureC).isNotEmpty)
                      _metaChip(context, Icons.cloud_outlined, atmosphereLabel(match.weatherCondition, match.temperatureC)),
                    _metaChip(
                      context,
                      Icons.timer_outlined,
                      '${match.durationMinutes} dk',
                    ),
                    _metaChip(
                      context,
                      Icons.account_tree_outlined,
                      '${match.teamSizeLabel} • ${match.formationName}',
                    ),
                    _metaChip(
                      context,
                      Icons.balance_outlined,
                      'Denge %${match.balancePercent.round()}',
                    ),
                  ],
                ),
                if (match.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(match.notes),
                ],
                const SizedBox(height: 14),
                _scoreCard(context, match),
                if (match.teamASlots.isNotEmpty && match.teamBSlots.isNotEmpty)
                  MatchPredictionCard(key: ValueKey(match.id), controller: controller, match: match, autoRefresh: true),
                if (match.isCompleted) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(onPressed: () => showSocialCard(context, heading: 'Maç sonucu', headline: '${match.scoreA} - ${match.scoreB}', subtitle: 'Takım A • Takım B', details: [match.title, _dateTime(match.playedAt)]), icon: const Icon(Icons.share_outlined), label: const Text('Sonucu paylaş')),
                    if (!match.mvpVotingOpen && !match.mvpResultPending && match.mvpPlayerId != null && match.mvpPlayerName != null)
                      OutlinedButton.icon(onPressed: () => showSocialCard(context, heading: 'Maçın oyuncusu • MVP', headline: match.mvpPlayerName ?? 'Oyuncu', subtitle: match.title, details: ['${match.scoreA} - ${match.scoreB}', _dateTime(match.playedAt)]), icon: const Icon(Icons.emoji_events_outlined), label: const Text('MVP paylaş')),
                  ]),
                ],
                if (match.events.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  _sectionTitle(context, 'Maç Akışı', Icons.timeline_outlined),
                  const SizedBox(height: 8),
                  MatchTimeline(
                    match: match,
                    onVideoTap: (event) => _playGoalVideo(context, match, event),
                    onAddVideo: controller.canManageMatches
                        ? (event) => _attachGoalVideo(context, match, event)
                        : null,
                  ),
                ],
                if (_canReplace(match) && match.allPlayers.isNotEmpty)
                  OutlinedButton.icon(onPressed: _replacing ? null : () => _replacePlayer(context, match), icon: const Icon(Icons.person_add_alt_1), label: const Text('Gelmeyen Oyuncunun Yerine Ekle')),
                if (_canReplace(match) && match.hasLineup)
                  OutlinedButton.icon(onPressed: _replacing ? null : () => _swapPlanned(context, match), icon: const Icon(Icons.swap_horiz), label: const Text('Takımlar arası mevki takası')),
                if (match.isCompleted) ...[
                  const SizedBox(height: 18),
                  _mvpCard(context, match),
                  if (controller.canManageMatches && controller.cloudEnabled && match.allPlayers.length >= 2)
                    OutlinedButton.icon(onPressed: () => _swapPlayers(context, match), icon: const Icon(Icons.swap_horiz), label: const Text('Kadroda Yer Değiştir')),
                ],
                const SizedBox(height: 18),
                _attendancePanel(context, match),
                const SizedBox(height: 18),
                if (compact) ...[
                  _roster(
                    context,
                    'Takım A',
                    match.teamA,
                    Color(match.teamAColorValue),
                    match,
                  ),
                  const SizedBox(height: 10),
                  _roster(
                    context,
                    'Takım B',
                    match.teamB,
                    Color(match.teamBColorValue),
                    match,
                  ),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _roster(
                          context,
                          'Takım A',
                          match.teamA,
                          Color(match.teamAColorValue),
                          match,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _roster(
                          context,
                          'Takım B',
                          match.teamB,
                          Color(match.teamBColorValue),
                          match,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: scheme.outlineVariant),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: compact
                ? Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Kapat'),
                        ),
                      ),
                      if (controller.canManageMatches) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: () => _editResult(context, match),
                            icon: const Icon(Icons.scoreboard_outlined),
                            label: Text(
                              match.isCompleted
                                  ? 'Sonucu Güncelle'
                                  : 'Skor / Olay Gir',
                            ),
                          ),
                        ),
                      ],
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (controller.canManageMatches)
                        OutlinedButton.icon(
                          onPressed: () => _editResult(context, match),
                          icon: const Icon(Icons.scoreboard_outlined),
                          label: Text(
                            match.isCompleted
                                ? 'Sonucu Güncelle'
                                : 'Skor / Olay Gir',
                          ),
                        ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Kapat'),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _attendancePanel(BuildContext context, MatchRecord match) {
    final scheme = Theme.of(context).colorScheme;
    final selectedId = controller.selectedPlayerId;
    final myAttendance = selectedId == null
        ? null
        : match.attendanceByPlayerId[selectedId];

    final players = [...controller.footballPlayers]
      ..sort((a, b) {
        final aStatus = match.attendanceByPlayerId[a.id];
        final bStatus = match.attendanceByPlayerId[b.id];
        int rank(AttendanceStatus? status) => switch (status) {
              AttendanceStatus.going => 0,
              AttendanceStatus.maybe => 1,
              AttendanceStatus.notGoing => 2,
              null => 3,
            };
        final statusCompare = rank(aStatus).compareTo(rank(bStatus));
        if (statusCompare != 0) return statusCompare;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    final going = players
        .where((p) => match.attendanceByPlayerId[p.id] == AttendanceStatus.going)
        .toList();
    final maybe = players
        .where((p) => match.attendanceByPlayerId[p.id] == AttendanceStatus.maybe)
        .toList();
    final notGoing = players
        .where((p) => match.attendanceByPlayerId[p.id] == AttendanceStatus.notGoing)
        .toList();
    final noResponse = players
        .where((p) => !match.attendanceByPlayerId.containsKey(p.id))
        .toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(.28),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withOpacity(.50)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.groups_2_outlined, color: scheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Katılımcılar',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
              if (!match.isCompleted)
                Text(
                  '${players.length} oyuncu',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _attendanceCountChip(
                context,
                icon: Icons.check_circle_outline,
                label: 'Geliyor',
                count: going.length,
                color: Colors.green,
              ),
              _attendanceCountChip(
                context,
                icon: Icons.help_outline,
                label: 'Belirsiz',
                count: maybe.length,
                color: Colors.orange,
              ),
              _attendanceCountChip(
                context,
                icon: Icons.cancel_outlined,
                label: 'Gelmiyor',
                count: notGoing.length,
                color: scheme.error,
              ),
              _attendanceCountChip(
                context,
                icon: Icons.hourglass_empty_rounded,
                label: 'Cevap Yok',
                count: noResponse.length,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
          if (selectedId != null && controller.selectedPlayer?.footballEnabled == true && controller.isAuthenticated && (controller.canManageMatches || (!match.isCompleted && !match.isLive && !match.isLivePaused))) ...[
            const SizedBox(height: 14),
            Text(
              controller.canManageMatches ? 'Senin katılımın' : 'Katılım durumun',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: AttendanceStatus.values.map((status) {
                return ChoiceChip(
                  selected: myAttendance == status,
                  avatar: Icon(_attendanceIcon(status), size: 17),
                  label: Text(status.label),
                  onSelected: _attendanceBusy ? null : (selected) => _setAttendance(context, match, selected ? status : null),
                );
              }).toList(),
            ),
            const Padding(padding: EdgeInsets.only(top: 6), child: Text('Cevabını kaldırmak için seçili seçeneğe tekrar dokun.')),
          ],
          if (controller.isAuthenticated && players.isNotEmpty) ...[
            const SizedBox(height: 14),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              initiallyExpanded: controller.canManageMatches,
              title: Text(
                controller.canManageMatches
                    ? 'Tüm oyuncuların katılımı'
                    : 'Kim geliyor?',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: Text(
                controller.canManageMatches
                    ? 'Durumları gör ve gerektiğinde değiştir.'
                    : 'Takımın katılım durumunu görüntüle.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              children: [
                _attendanceGroup(
                  context,
                  match,
                  title: 'Geliyor',
                  icon: Icons.check_circle_outline,
                  color: Colors.green,
                  players: going,
                ),
                _attendanceGroup(
                  context,
                  match,
                  title: 'Belirsiz',
                  icon: Icons.help_outline,
                  color: Colors.orange,
                  players: maybe,
                ),
                _attendanceGroup(
                  context,
                  match,
                  title: 'Gelmiyor',
                  icon: Icons.cancel_outlined,
                  color: scheme.error,
                  players: notGoing,
                ),
                _attendanceGroup(
                  context,
                  match,
                  title: 'Cevap Yok',
                  icon: Icons.hourglass_empty_rounded,
                  color: scheme.onSurfaceVariant,
                  players: noResponse,
                ),
              ],
            ),
          ],
          if (controller.canManageMatches && !match.isCompleted) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: noResponse.isEmpty && maybe.isEmpty
                    ? null
                    : () => _sendAttendanceReminder(context, match),
                icon: const Icon(Icons.notifications_active_outlined),
                label: Text(
                  noResponse.isEmpty && maybe.isEmpty
                      ? 'Herkes katılımını bildirdi'
                      : 'Cevap bekleyenlere hatırlatma gönder',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _attendanceCountChip(
    BuildContext context, {
    required IconData icon,
    required String label,
    required int count,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 5),
          Text(
            '$label $count',
            style: TextStyle(fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }

  Widget _attendanceGroup(
    BuildContext context,
    MatchRecord match, {
    required String title,
    required IconData icon,
    required Color color,
    required List<Player> players,
  }) {
    if (players.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        decoration: BoxDecoration(
          color: color.withOpacity(.045),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(.16)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 5),
              child: Row(
                children: [
                  Icon(icon, size: 17, color: color),
                  const SizedBox(width: 6),
                  Text(
                    '$title • ${players.length}',
                    style: TextStyle(fontWeight: FontWeight.w900, color: color),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < players.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 12, endIndent: 12),
              _attendancePlayerRow(context, match, players[i], color),
            ],
          ],
        ),
      ),
    );
  }

  Widget _attendancePlayerRow(
    BuildContext context,
    MatchRecord match,
    Player player,
    Color color,
  ) {
    final status = match.attendanceByPlayerId[player.id];
    final canEdit = controller.canManageMatches;
    final isMe = controller.selectedPlayerId == player.id;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: color.withOpacity(.12),
            child: Text(
              player.name.isEmpty ? '?' : player.name.characters.first.toUpperCase(),
              style: TextStyle(fontWeight: FontWeight.w900, color: color),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    player.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                if (isMe) ...[
                  const SizedBox(width: 6),
                  const Text(
                    'SEN',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900),
                  ),
                ],
              ],
            ),
          ),
          if (_canReplace(match) && match.containsPlayer(player.id) && status == AttendanceStatus.notGoing)
            IconButton(tooltip: 'Yerine oyuncu seç', onPressed: _replacing ? null : () => _replacePlayer(context, match, outgoingId: player.id), icon: const Icon(Icons.person_add_alt_1)),
          if (canEdit)
            PopupMenuButton<String>(
              tooltip: 'Katılım durumunu değiştir',
              onSelected: (value) => _setAttendanceForPlayer(
                context,
                match,
                player,
                attendanceStatusFromDb(value),
              ),
              itemBuilder: (_) => [
                const PopupMenuItem<String>(value: 'clear', child: Text('Cevabı kaldır')),
                ...AttendanceStatus.values
                  .map(
                    (value) => PopupMenuItem<String>(
                      value: value.dbValue,
                      child: Row(
                        children: [
                          Icon(_attendanceIcon(value), size: 18),
                          const SizedBox(width: 8),
                          Text(value.label),
                          if (status == value) ...[
                            const Spacer(),
                            const Icon(Icons.check, size: 18),
                          ],
                        ],
                      ),
                    ),
                  )
                  .toList(),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: color.withOpacity(.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(status == null ? Icons.hourglass_empty_rounded : _attendanceIcon(status), size: 16, color: color),
                    const SizedBox(width: 4),
                    Text(
                      status?.label ?? 'Cevap Yok',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.arrow_drop_down, size: 18, color: color),
                  ],
                ),
              ),
            )
          else
            Text(
              status?.label ?? 'Cevap Yok',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
            ),
        ],
      ),
    );
  }

  IconData _attendanceIcon(AttendanceStatus status) => switch (status) {
        AttendanceStatus.going => Icons.check_circle_outline,
        AttendanceStatus.maybe => Icons.help_outline,
        AttendanceStatus.notGoing => Icons.cancel_outlined,
      };

  Future<void> _setAttendanceForPlayer(
    BuildContext context,
    MatchRecord match,
    Player player,
    AttendanceStatus? status,
  ) async {
    if (_attendanceBusy) return;
    setState(() => _attendanceBusy = true);
    try {
      await controller.setAttendance(match, status, playerId: player.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${player.name}: ${status?.label ?? 'Cevap yok'}')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally { if (mounted) setState(() => _attendanceBusy = false); }
  }

  Widget _metaChip(BuildContext context, IconData icon, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(.36),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant.withOpacity(.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: scheme.primary),
          const SizedBox(width: 5),
          Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _scoreCard(BuildContext context, MatchRecord match) {
    final scheme = Theme.of(context).colorScheme;
    final colorA = Color(match.teamAColorValue);
    final colorB = Color(match.teamBColorValue);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(.22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withOpacity(.55)),
      ),
      child: match.isCompleted
          ? Row(
              children: [
                Expanded(
                  child: _teamScoreLabel('Takım A', match.scoreA, colorA),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    '-',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
                Expanded(
                  child: _teamScoreLabel('Takım B', match.scoreB, colorB),
                ),
              ],
            )
          : const Center(
              child: Chip(
                avatar: Icon(Icons.schedule_outlined),
                label: Text('SKOR BEKLİYOR'),
              ),
            ),
    );
  }

  Widget _teamScoreLabel(String title, int score, Color color) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(radius: 5, backgroundColor: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          '$score',
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String title, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 19, color: scheme.primary),
        const SizedBox(width: 7),
        Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w900),
        ),
      ],
    );
  }

  bool _replacing = false;
  bool _attendanceBusy = false;

  bool _canReplace(MatchRecord match) => controller.canManageMatches &&
      !match.isCompleted && match.liveStatus == MatchLiveStatus.notStarted &&
      match.events.isEmpty && match.scoreA == 0 && match.scoreB == 0 &&
      match.goalsByPlayerId.values.every((n) => n == 0);

  bool _renaming = false;

  Future<void> _rename(BuildContext context, MatchRecord match) async {
    if (_renaming || !controller.canManageMatches) return;
    final name = await askMatchTitle(context, match.title);
    if (name == null || !mounted || !context.mounted || name == match.title) return;
    setState(() => _renaming = true);
    try {
      await controller.renameMatch(match.id, name);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Maç adı güncellendi.')));
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Maç adı kaydedilemedi.')));
    } finally { if (mounted) setState(() => _renaming = false); }
  }

  Future<void> _swapPlanned(BuildContext context, MatchRecord match) async {
    if (_replacing || !canRearrangeFootballMatch(match)) return;
    String? a, b;
    final confirmed = await showDialog<bool>(context: context, builder: (dialog) => StatefulBuilder(
      builder: (ctx, change) {
        final pos = match.teamASlots[a]?.position;
        final choices = match.teamBSlots.entries.where((e) => pos != null && e.value.position == pos);
        return AlertDialog(scrollable: true, title: const Text('Takımlar arası mevki takası'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Takım A ve Takım B yalnızca aynı maç mevkisindeki oyuncuları takas edebilir.'),
            DropdownButtonFormField<String>(value: a, isExpanded: true,
              decoration: const InputDecoration(labelText: 'Takım A'),
              items: [for(final e in match.teamASlots.entries) DropdownMenuItem(value: e.key, child: Text('${e.value.name} · ${positionToText(e.value.position)}', overflow: TextOverflow.ellipsis))],
              onChanged: (v) => change(() { a = v; b = null; })),
            DropdownButtonFormField<String>(key: ValueKey(a), value: b, isExpanded: true,
              decoration: const InputDecoration(labelText: 'Takım B'),
              items: [for(final e in choices) DropdownMenuItem(value: e.key, child: Text('${e.value.name} · ${positionToText(e.value.position)}', overflow: TextOverflow.ellipsis))],
              onChanged: choices.isEmpty ? null : (v) => change(() => b = v)),
            if (a != null && choices.isEmpty) const Text('Karşı takımda aynı mevkide oyuncu yok.'),
          ]), actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: a == null || b == null ? null : () => Navigator.pop(dialog, true), child: const Text('Takas et')),
          ]);
      }));
    if (confirmed != true || a == null || b == null || !mounted || !context.mounted) return;
    setState(() => _replacing = true);
    try {
      final size = TeamSize.values.firstWhere((s) => s.label == match.teamSizeLabel, orElse: () => TeamSize.eight);
      final result = TeamResult(formation: formationById(match.formationId, fallback: size),
        teamASlots: match.teamASlots, teamBSlots: match.teamBSlots,
        balancingRatings: {for (final p in match.allPlayers) p.id: controller.players.any((x)=>x.id==p.id) ? controller.effectiveRatingForPlayer(p.id) : p.rating});
      await controller.savePlannedLayout(match, result.swapBetweenTeams(a!, b!));
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Takas kaydedildi.')));
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Takas kaydedilemedi. Maçı yenileyin.')));
    } finally { if (mounted) setState(() => _replacing = false); }
  }

  Future<void> _replacePlayer(BuildContext context, MatchRecord match, {int? outgoingId}) async {
    if (_replacing || !_canReplace(match)) return;
    final candidates = controller.footballPlayers.where((p) => !match.containsPlayer(p.id)).toList()
      ..sort((a, b) {
        int rank(Player p) => switch (match.attendanceByPlayerId[p.id]) {
          AttendanceStatus.going => 0, AttendanceStatus.maybe => 1, null => 2, AttendanceStatus.notGoing => 3,
        };
        final cmp = rank(a).compareTo(rank(b));
        return cmp != 0 ? cmp : a.name.compareTo(b.name);
      });
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kadro dışında futbol oyuncusu yok. Önce Oyuncular bölümünden ekleyin.')));
      return;
    }
    int? outgoing = outgoingId, incoming;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, change) => AlertDialog(
      title: const Text('Gelmeyen oyuncuyu değiştir'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Yeni oyuncu aynı takım ve saha konumuna yerleşir. Diğer oyuncular değişmez.'),
        DropdownButtonFormField<int>(value: outgoing, isExpanded: true, decoration: const InputDecoration(labelText: 'Gelmeyen oyuncu'), items: [for (final p in match.allPlayers) DropdownMenuItem(value: p.id, child: Text('${p.name} · Takım ${match.teamForPlayer(p.id)} · ${match.attendanceByPlayerId[p.id]?.label ?? 'Cevap yok'}', overflow: TextOverflow.ellipsis))], onChanged: (v) => change(() => outgoing = v)),
        DropdownButtonFormField<int>(value: incoming, isExpanded: true, decoration: const InputDecoration(labelText: 'Yerine gelecek oyuncu'), items: [for (final p in candidates) DropdownMenuItem(value: p.id, child: Text('${p.name} · ${match.attendanceByPlayerId[p.id]?.label ?? 'Cevap yok'}', overflow: TextOverflow.ellipsis))], onChanged: (v) => change(() => incoming = v)),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')), FilledButton(onPressed: outgoing == null || incoming == null ? null : () => Navigator.pop(ctx, true), child: const Text('Değiştir'))],
    )));
    if (ok != true || !mounted || !context.mounted || outgoing == null || incoming == null) return;
    setState(() => _replacing = true);
    try {
      await controller.replacePlannedPlayer(match.id, outgoing!, incoming!);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Oyuncu değiştirildi.')));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Oyuncu değiştirilemedi. Maçı yenileyin: $e')));
    } finally { if (mounted) setState(() => _replacing = false); }
  }

  Future<void> _swapPlayers(BuildContext context, MatchRecord match) async {
    int? first, second;
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, setState) {
      List<DropdownMenuItem<int>> options(int? other) => match.allPlayers.where((p) => p.id != other).map((p) => DropdownMenuItem(value: p.id, child: Text('${p.name} • ${match.teamForPlayer(p.id)}'))).toList();
      return AlertDialog(title: const Text('Oyuncuların yerini değiştir'), content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Olaylar oyuncuda kalır, takım ve skor yeniden hesaplanır. Yanlış gol sahibini Sonucu Güncelle ekranından değiştirin. Uyumsuz asist/bağlı olay varsa işlem iptal edilir.'),
        DropdownButtonFormField<int>(value: first, isExpanded: true, decoration: const InputDecoration(labelText: 'İlk oyuncu'), items: options(second), onChanged: (v) => setState(() => first = v)),
        DropdownButtonFormField<int>(value: second, isExpanded: true, decoration: const InputDecoration(labelText: 'İkinci oyuncu'), items: options(first), onChanged: (v) => setState(() => second = v)),
      ]), actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('İptal')), FilledButton(onPressed: first == null || second == null ? null : () => Navigator.pop(dialogContext, true), child: const Text('Değiştir'))]);
    }));
    if (confirmed != true || first == null || second == null || !context.mounted) return;
    try {
      await controller.swapCompletedPlayers(match.id, first!, second!);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kadro güncellendi.')));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Widget _mvpCard(BuildContext context, MatchRecord match) {
    final scheme = Theme.of(context).colorScheme;
    final myVoteId = controller.myMvpVoteForMatch(match.id);
    Player? myVote;
    if (myVoteId != null) {
      for (final player in match.allPlayers) {
        if (player.id == myVoteId) {
          myVote = player;
          break;
        }
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.tertiaryContainer.withOpacity(.65),
            scheme.primaryContainer.withOpacity(.38),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.workspace_premium_outlined),
              SizedBox(width: 7),
              Text(
                'Maçın Oyuncusu',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('Toplam oy: ${match.mvpVoteCount}'),
          if (match.mvpVotingOpen)
            StreamBuilder<int>(stream: Stream<int>.periodic(const Duration(seconds: 1), (i) => i), builder: (context, snapshot) {
              final remaining = match.mvpVotingEndsAt!.difference(DateTime.now());
              return Text(remaining.isNegative ? 'Süre doldu • Sonucu yenileyin' : 'Kalan süre: ${remaining.inHours} sa ${remaining.inMinutes % 60} dk ${remaining.inSeconds % 60} sn');
            }),
          TextButton.icon(onPressed: _refreshing || !controller.cloudEnabled ? null : () => _refreshVoting(), icon: const Icon(Icons.refresh), label: Text(_refreshing ? 'Güncelleniyor…' : 'Oylamayı yenile')),
          if (match.mvpPlayerId != null && !match.mvpVotingOpen && !match.mvpResultPending)
            Text(
              '🏆 ${match.mvpPlayerName ?? 'Oyuncu'}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            )
          else
            Text(
              match.mvpVotingOpen ? 'Sonuçlar oylama bitince açıklanır.' : match.mvpResultPending ? 'Oylama tamamlandı • Sonuç hesaplanıyor.' : 'Oylama kapalı • Kazanan yok veya eşitlik.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          if (myVote != null) ...[
            const SizedBox(height: 5),
            Text(
              'Senin oyun: ${myVote.name}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
          if (controller.isAdmin && controller.cloudEnabled && controller.isAuthenticated) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => FootballMvpAdminDialog(controller: controller, match: match),
              ),
              icon: const Icon(Icons.bar_chart_rounded),
              label: const Text('Oy dağılımını gör · Admin'),
            ),
          ],
          if (controller.canVoteForMvp(match)) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _chooseMvp(context, match),
              icon: const Icon(Icons.how_to_vote_outlined),
              label: Text(myVote == null ? 'MVP Oyu Ver' : 'Oyunu Değiştir'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _chooseMvp(BuildContext context, MatchRecord match) async {
    final current = controller.myMvpVoteForMatch(match.id);
    final candidates = match.allPlayers.where((p) => p.id != controller.appUser?.playerId).toList();
    final selected = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * .78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Maçın oyuncusuna oy ver',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.all(10),
                itemCount: candidates.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final player = candidates[index];
                  final form = controller.formRatingForPlayer(player.id);
                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    selected: current == player.id,
                    selectedTileColor:
                        Theme.of(context).colorScheme.primaryContainer,
                    leading: CircleAvatar(
                      child: Text(
                        player.name.isEmpty ? '?' : player.name[0].toUpperCase(),
                      ),
                    ),
                    title: Text(
                      player.name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      '${positionToText(player.position)} • Form ${form.toStringAsFixed(1)}',
                    ),
                    trailing: current == player.id
                        ? const Icon(Icons.check_circle)
                        : const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pop(sheetContext, player.id),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (selected == null || !context.mounted) return;
    try {
      await controller.castMvpVote(match, selected);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('MVP oyun kaydedildi.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _sendAttendanceReminder(
    BuildContext context,
    MatchRecord match,
  ) async {
    try {
      final count = await controller.sendAttendanceReminder(match);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? '$count oyuncuya katılım hatırlatması gönderildi.'
                : 'Hatırlatma bekleyen oyuncu bulunamadı veya daha önce gönderildi.',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _setAttendance(
    BuildContext context,
    MatchRecord match,
    AttendanceStatus? status,
  ) async {
    if (_attendanceBusy) return;
    setState(() => _attendanceBusy = true);
    try {
      await controller.setAttendance(match, status);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(status == null ? 'Katılım cevabın kaldırıldı.' : 'Katılım durumun: ${status.label}')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally { if (mounted) setState(() => _attendanceBusy = false); }
  }

  Future<void> _editResult(BuildContext context, MatchRecord match) async {
    Navigator.pop(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      onEditResult(match);
    });
  }

  Widget _roster(
    BuildContext context,
    String title,
    List<Player> players,
    Color color,
    MatchRecord match,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final selectedId = controller.selectedPlayerId;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 8),
          for (final player in players)
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              decoration: BoxDecoration(
                color: selectedId == player.id
                    ? scheme.primaryContainer.withOpacity(.70)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          positionToText(player.position),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (_canReplace(match))
                    IconButton(tooltip: 'Yerine oyuncu seç', onPressed: _replacing ? null : () => _replacePlayer(context, match, outgoingId: player.id), icon: const Icon(Icons.swap_horiz)),
                  if (selectedId == player.id)
                    const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Text(
                        'SEN',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
                      ),
                    ),
                  if (!match.mvpVotingOpen && match.playerWasMvp(player.id))
                    const Padding(
                      padding: EdgeInsets.only(right: 5),
                      child: Text('🏆'),
                    ),
                  if (match.goalsForPlayer(player.id) > 0)
                    Text('⚽${match.goalsForPlayer(player.id)} '),
                  if (match.assistsForPlayer(player.id) > 0)
                    Text('🅰${match.assistsForPlayer(player.id)}'),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
