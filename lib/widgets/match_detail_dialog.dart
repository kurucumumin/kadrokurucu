import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/attendance.dart';
import '../models/match_event.dart';
import '../models/match_record.dart';
import '../models/player.dart';
import '../models/position.dart';
import '../services/app_controller.dart';
import '../services/video_probe.dart';
import 'goal_video_dialog.dart';
import 'legal_consent.dart';
import 'match_timeline.dart';

class MatchDetailDialog extends StatelessWidget {
  final AppController controller;
  final String matchId;
  final Future<void> Function(MatchRecord match) onEditResult;

  const MatchDetailDialog({
    super.key,
    required this.controller,
    required this.matchId,
    required this.onEditResult,
  });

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
                        Icons.location_on_outlined,
                        match.venue,
                      ),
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
                if (match.isCompleted) ...[
                  const SizedBox(height: 18),
                  _mvpCard(context, match),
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

    final players = [...controller.players]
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
          if (selectedId != null && controller.isAuthenticated && !match.isCompleted) ...[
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
                  onSelected: (_) => _setAttendance(context, match, status),
                );
              }).toList(),
            ),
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
    final canEdit = controller.canManageMatches && !match.isCompleted;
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
          if (canEdit)
            PopupMenuButton<AttendanceStatus>(
              tooltip: 'Katılım durumunu değiştir',
              onSelected: (value) => _setAttendanceForPlayer(
                context,
                match,
                player,
                value,
              ),
              itemBuilder: (_) => AttendanceStatus.values
                  .map(
                    (value) => PopupMenuItem(
                      value: value,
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
    AttendanceStatus status,
  ) async {
    try {
      await controller.setAttendance(match, status, playerId: player.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${player.name}: ${status.label}')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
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
          if (match.mvpPlayerId != null)
            Text(
              '🏆 ${match.mvpPlayerName ?? 'Oyuncu'}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            )
          else
            Text(
              'Oylama devam ediyor veya oylar eşit.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          if (myVote != null) ...[
            const SizedBox(height: 5),
            Text(
              'Senin oyun: ${myVote.name}',
              style: const TextStyle(fontWeight: FontWeight.w700),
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
                itemCount: match.allPlayers.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final player = match.allPlayers[index];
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
    AttendanceStatus status,
  ) async {
    try {
      await controller.setAttendance(match, status);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Katılım durumun: ${status.label}')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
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
                  if (selectedId == player.id)
                    const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Text(
                        'SEN',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
                      ),
                    ),
                  if (match.playerWasMvp(player.id))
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
