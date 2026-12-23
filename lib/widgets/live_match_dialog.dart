import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/match_event.dart';
import '../models/match_live_status.dart';
import '../models/match_record.dart';
import '../models/player.dart';
import '../services/app_controller.dart';
import '../services/video_probe.dart';
import 'goal_video_dialog.dart';
import 'match_timeline.dart';

class LiveMatchDialog extends StatefulWidget {
  final AppController controller;
  final MatchRecord match;

  const LiveMatchDialog({
    super.key,
    required this.controller,
    required this.match,
  });

  @override
  State<LiveMatchDialog> createState() => _LiveMatchDialogState();
}

class _LiveMatchDialogState extends State<LiveMatchDialog> {
  late MatchRecord _match;
  Timer? _ticker;
  Timer? _spectatorTicker;
  bool _polling = false;
  bool _stale = false;
  bool get _readOnly => !widget.controller.canManageMatches;

  Future<void> _pollScore() async {
    if (_polling || !_readOnly || !mounted) return;
    final repo = widget.controller.remoteRepository;
    if (repo == null) return;
    _polling = true;
    try {
      final matches = await repo.fetchMatches(matchId: _match.id);
      if (!mounted) return;
      setState(() {
        if (matches.isNotEmpty) _match = matches.first;
        _stale = matches.isEmpty;
        _now = DateTime.now();
      });
    } catch (_) {
      if (mounted) setState(() => _stale = true);
    } finally { _polling = false; }
  }
  DateTime _now = DateTime.now();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _match = widget.match;
    if (_readOnly) {
      _pollScore();
      _spectatorTicker = Timer.periodic(const Duration(seconds: 5), (_) => _pollScore());
    }
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_match.isLive) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _spectatorTicker?.cancel();
    super.dispose();
  }

  int get _elapsedSeconds => _match.elapsedSecondsAt(_now);

  int get _currentMinute {
    final minute = (_elapsedSeconds ~/ 60) + 1;
    return minute.clamp(1, _match.durationMinutes);
  }

  String get _clockText {
    final total = _elapsedSeconds;
    final minutes = total ~/ 60;
    final seconds = total % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Map<int, int> _goalMap(List<MatchEvent> events) {
    final result = <int, int>{};
    for (final event in events.where((item) => item.type.creditsPlayerGoal)) {
      result[event.playerId] = (result[event.playerId] ?? 0) + 1;
    }
    return result;
  }

  Future<void> _setStateAction(LiveMatchAction action) async {
    if (_busy || _readOnly) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await widget.controller.changeLiveMatchState(_match, action);
      if (!mounted) return;
      setState(() {
        _match = updated;
        _now = DateTime.now();
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.controller.syncError ?? 'Canlı maç durumu güncellenemedi.';
      });
    }
  }

  Future<void> _saveProgress(MatchRecord next) async {
    if (_busy || _readOnly) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.saveLiveMatchProgress(next);
      if (!mounted) return;
      setState(() {
        _match = next;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.controller.syncError ?? 'Canlı maç kaydedilemedi.';
      });
    }
  }

  int _knownScore(String team) =>
      _match.events.where((event) => event.scoringTeam == team).length;

  Future<void> _changeScore(String team, int delta) async {
    final current = team == 'A' ? _match.scoreA : _match.scoreB;
    final minimum = _knownScore(team);
    final nextValue = (current + delta).clamp(minimum, 99);
    if (nextValue == current) return;
    final next = _match.copyWith(
      scoreA: team == 'A' ? nextValue : _match.scoreA,
      scoreB: team == 'B' ? nextValue : _match.scoreB,
    );
    await _saveProgress(next);
  }

  Future<void> _addEvent({String? team}) async {
    if (_readOnly || _busy) return;
    if (!_match.isLive && !_match.isLivePaused) {
      setState(() => _error = 'Olay eklemek için önce maçı başlat.');
      return;
    }

    final event = await showModalBottomSheet<MatchEvent>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _LiveEventSheet(
        match: _match,
        defaultMinute: _currentMinute,
        initialTeam: team ?? 'A',
      ),
    );
    if (event == null || !mounted || _readOnly || _busy) return;
    final normalizedEvent = event.clientEventId.isEmpty
        ? event.copyWith(
            clientEventId:
                '${DateTime.now().microsecondsSinceEpoch}-${event.playerId}',
          )
        : event;

    final events = [..._match.events, normalizedEvent]
      ..sort((a, b) => (a.minute ?? 999).compareTo(b.minute ?? 999));
    var scoreA = _match.scoreA;
    var scoreB = _match.scoreB;
    if (normalizedEvent.scoringTeam == 'A') scoreA++;
    if (normalizedEvent.scoringTeam == 'B') scoreB++;

    await _saveProgress(
      _match.copyWith(
        scoreA: scoreA,
        scoreB: scoreB,
        events: events,
        goalsByPlayerId: _goalMap(events),
      ),
    );
  }

  Future<void> _undoLastEvent() async {
    if (_readOnly || _busy || _match.events.isEmpty) return;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Son olay silinsin mi?'),
      content: Text('${_match.events.last.playerName} • ${_match.events.last.type.label}'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('İptal')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Geri al'))],
    ));
    if (!mounted || confirmed != true || _busy || _readOnly) return;
    final events = [..._match.events];
    final removed = events.removeLast();
    var scoreA = _match.scoreA;
    var scoreB = _match.scoreB;
    if (removed.scoringTeam == 'A' && scoreA > 0) scoreA--;
    if (removed.scoringTeam == 'B' && scoreB > 0) scoreB--;
    await _saveProgress(
      _match.copyWith(
        scoreA: scoreA,
        scoreB: scoreB,
        events: events,
        goalsByPlayerId: _goalMap(events),
      ),
    );
  }

  Future<void> _attachGoalVideo(MatchEvent event) async {
    if (_busy || !event.type.supportsGoalVideo) return;
    try {
      final file = await FilePicker.pickFile(
  type: FileType.video,
);

if (file == null || !mounted) return;

final fileSize = await file.length();
if (!mounted) return;

if (fileSize > 25 * 1024 * 1024) {
  setState(() => _error = 'Gol videosu en fazla 25 MB olabilir.');
  return;
}

final bytes = await file.readAsBytes();
if (!mounted) return;

if (bytes.isEmpty) {
  setState(() => _error = 'Video dosyası okunamadı.');
  return;
}

if (bytes.length > 25 * 1024 * 1024) {
  setState(() => _error = 'Gol videosu en fazla 25 MB olabilir.');
  return;
}

      setState(() {
        _busy = true;
        _error = null;
      });
      final duration = await probeVideoDuration(file.xFile.path);
      final durationSeconds = (duration.inMilliseconds / 1000).ceil();
      if (durationSeconds < 1 || durationSeconds > 10) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'Gol videosu en fazla 10 saniye olabilir. Seçilen video: ${duration.inSeconds} sn.';
        });
        return;
      }
      final updated = await widget.controller.attachGoalVideo(
        match: _match,
        event: event,
        bytes: bytes,
        fileName: file.name,
        durationSeconds: durationSeconds,
      );
      if (!mounted) return;
      setState(() {
        _match = updated;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _playGoalVideo(MatchEvent event) async {
    final path = event.videoPath;
    if (path == null || path.isEmpty) return;
    try {
      final url = await widget.controller.goalVideoSignedUrl(path);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => GoalVideoDialog(
          url: url,
          title: "${event.minute ?? '?'}' ${event.playerName}",
          onReport: widget.controller.isAuthenticated
              ? (reason) => widget.controller.reportGoalVideo(
                    match: _match,
                    event: event,
                    reason: reason,
                  )
              : null,
          onBlockUploader: widget.controller.isAuthenticated
              ? () => widget.controller.blockGoalVideoUploader(event)
              : null,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      setState(() => _error = 'Video açılamadı: $message');
    }
  }

  Future<void> _finish() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Maçı bitir?'),
        content: Text(
          'Maç ${_match.scoreA}-${_match.scoreB} olarak tamamlanacak. Sonrasında istatistiklere dahil edilir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.sports_score),
            label: const Text('Maçı Bitir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await widget.controller.finishLiveMatch(_match);
      if (!mounted) return;
      _match = updated;
      Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.controller.syncError ?? 'Maç tamamlanamadı.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 700;
    final content = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Canlı Maç', style: TextStyle(fontWeight: FontWeight.w900)),
            Text(
              _match.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            icon: const Icon(Icons.close),
            tooltip: 'Kapat',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  compact ? 12 : 22,
                  12,
                  compact ? 12 : 22,
                  18,
                ),
                children: [
                  _statusPanel(scheme, compact),
                  const SizedBox(height: 12),
                  _scoreboard(scheme, compact),
                  const SizedBox(height: 12),
                  if (_error != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: scheme.onErrorContainer,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_readOnly) Text(_stale ? 'Bağlantı sorunu • son alınan skor gösteriliyor' : 'İzleyici modu • skor 5 saniyede bir yenilenir'),
                  if (!_readOnly && !_match.isCompleted) ...[
                  Row(children: [for (final team in ['A', 'B']) Expanded(child: Padding(
                    padding: const EdgeInsets.all(4), child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                      onPressed: _busy || (!_match.isLive && !_match.isLivePaused) ? null : () => _addEvent(team: team),
                      icon: const Icon(Icons.sports_soccer), label: Text('Takım $team Gol'),
                    ),
                  ))]),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy ? null : () => _addEvent(),
                          icon: const Icon(Icons.add_circle_outline),
                          label: const Text('Maç Olayı Ekle'),
                        ),
                      ),
                      if (_match.events.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          onPressed: _busy ? null : _undoLastEvent,
                          icon: const Icon(Icons.undo),
                          tooltip: 'Son olayı geri al',
                        ),
                      ],
                    ],
                  ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(Icons.timeline, color: scheme.primary),
                      const SizedBox(width: 7),
                      const Text(
                        'Maç Akışı',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  MatchTimeline(
                    match: _match,
                    onVideoTap: _playGoalVideo,
                    onAddVideo: _readOnly ? null : _attachGoalVideo,
                  ),
                ],
              ),
            ),
            if (!_match.isCompleted && !_readOnly)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 12),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border(top: BorderSide(color: scheme.outlineVariant)),
                ),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _finish,
                      icon: const Icon(Icons.flag_outlined),
                      label: const Text('Maçı Bitir ve İstatistiklere İşle'),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (compact) return Dialog.fullscreen(child: content);
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 900,
        height: size.height < 850 ? size.height - 40 : 810,
        child: content,
      ),
    );
  }

  Widget _statusPanel(ColorScheme scheme, bool compact) {
    final statusColor = _match.isLive
        ? Colors.red
        : _match.isLivePaused
            ? Colors.orange
            : scheme.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: statusColor.withOpacity(.25)),
      ),
      child: compact
          ? Column(
              children: [
                _clock(statusColor),
                const SizedBox(height: 10),
                if (!_readOnly && !_match.isCompleted) _liveControls(),
              ],
            )
          : Row(
              children: [
                Expanded(child: _clock(statusColor)),
                if (!_readOnly && !_match.isCompleted) _liveControls(),
              ],
            ),
    );
  }

  Widget _clock(Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          _match.liveStatus.label.toUpperCase(),
          style: TextStyle(color: color, fontWeight: FontWeight.w900),
        ),
        const SizedBox(width: 14),
        Text(
          _clockText,
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w900,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 7),
        Text('/ ${_match.durationMinutes}:00'),
      ],
    );
  }

  Widget _liveControls() {
    if (_match.liveStatus == MatchLiveStatus.notStarted) {
      return FilledButton.icon(
        onPressed: _busy ? null : () => _setStateAction(LiveMatchAction.start),
        icon: const Icon(Icons.play_arrow),
        label: const Text('Maçı Başlat'),
      );
    }
    if (_match.isLive) {
      return FilledButton.tonalIcon(
        onPressed: _busy ? null : () => _setStateAction(LiveMatchAction.pause),
        icon: const Icon(Icons.pause),
        label: const Text('Duraklat'),
      );
    }
    return FilledButton.icon(
      onPressed: _busy ? null : () => _setStateAction(LiveMatchAction.resume),
      icon: const Icon(Icons.play_arrow),
      label: const Text('Devam Et'),
    );
  }

  Widget _scoreboard(ColorScheme scheme, bool compact) {
    final aColor = Color(_match.teamAColorValue);
    final bColor = Color(_match.teamBColorValue);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(.22),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(child: _teamScore('Takım A', 'A', _match.scoreA, aColor)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 18),
            child: const Text(
              '-',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
            ),
          ),
          Expanded(child: _teamScore('Takım B', 'B', _match.scoreB, bColor)),
        ],
      ),
    );
  }

  Widget _teamScore(String label, String team, int score, Color color) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(radius: 6, backgroundColor: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          '$score',
          style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w900),
        ),
        if (!_readOnly && !_match.isCompleted) Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: _busy ? null : () => _changeScore(team, -1),
              icon: const Icon(Icons.remove_circle_outline),
              tooltip: 'Skor düzelt -1',
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: _busy ? null : () => _changeScore(team, 1),
              icon: const Icon(Icons.add_circle_outline),
              tooltip: 'Skor düzelt +1',
            ),
          ],
        ),
      ],
    );
  }
}

class _LiveEventSheet extends StatefulWidget {
  final MatchRecord match;
  final int defaultMinute;
  final String initialTeam;

  const _LiveEventSheet({
    required this.match,
    required this.defaultMinute,
    required this.initialTeam,
  });

  @override
  State<_LiveEventSheet> createState() => _LiveEventSheetState();
}

class _LiveEventSheetState extends State<_LiveEventSheet> {
  late String _team;
  MatchEventType _type = MatchEventType.goal;
  int? _playerId;
  int? _assistId;
  int? _relatedPlayerId;
  late final TextEditingController _minuteController;
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _team = widget.initialTeam;
    _minuteController = TextEditingController(text: '${widget.defaultMinute}');
    _noteController = TextEditingController();
  }

  @override
  void dispose() {
    _minuteController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  List<Player> get _players => _team == 'A' ? widget.match.teamA : widget.match.teamB;

  @override
  Widget build(BuildContext context) {
    final players = _players;
    if (_playerId != null && !players.any((p) => p.id == _playerId)) {
      _playerId = null;
    }
    final scorer = players.where((p) => p.id == _playerId).firstOrNull;
    final assists = players.where((p) => p.id != _playerId).toList();
    final oppositePlayers = _team == 'A' ? widget.match.teamB : widget.match.teamA;
    final relatedCandidates = _type == MatchEventType.substitution
        ? assists
        : (_type == MatchEventType.penaltyMissed ||
                _type == MatchEventType.penaltySaved)
            ? oppositePlayers
            : <Player>[];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Canlı Maç Olayı',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'A', label: Text('Takım A')),
                ButtonSegment(value: 'B', label: Text('Takım B')),
              ],
              selected: {_team},
              onSelectionChanged: (value) => setState(() {
                _team = value.first;
                _playerId = null;
                _assistId = null;
                _relatedPlayerId = null;
              }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: _playerId,
              decoration: const InputDecoration(
                labelText: 'Oyuncu',
                prefixIcon: Icon(Icons.person_outline),
              ),
              items: players
                  .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name)))
                  .toList(),
              onChanged: (value) => setState(() {
                _playerId = value;
                if (_assistId == value) _assistId = null;
                if (_relatedPlayerId == value) _relatedPlayerId = null;
              }),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: MatchEventType.values.map((type) {
                return ChoiceChip(
                  selected: _type == type,
                  label: Text('${type.symbol} ${type.compactLabel}'),
                  onSelected: (_) => setState(() {
                    _type = type;
                    if (!type.allowsAssist) _assistId = null;
                    if (!type.supportsRelatedPlayer) _relatedPlayerId = null;
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _minuteController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Dakika',
                prefixIcon: const Icon(Icons.schedule_outlined),
                helperText: 'Sayaçtan otomatik geldi. Gerekirse düzeltebilirsin.',
                suffixText: '/ ${widget.match.durationMinutes}',
              ),
            ),
            if (_type.allowsAssist && scorer != null) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: _assistId,
                decoration: const InputDecoration(
                  labelText: 'Asist (opsiyonel)',
                  prefixIcon: Icon(Icons.assistant_direction_outlined),
                ),
                items: [
                  const DropdownMenuItem<int>(
                    value: null,
                    child: Text('Asist yok / bilinmiyor'),
                  ),
                  ...assists.map(
                    (p) => DropdownMenuItem(value: p.id, child: Text(p.name)),
                  ),
                ],
                onChanged: (value) => setState(() => _assistId = value),
              ),
            ],
            if (_type.supportsRelatedPlayer && scorer != null) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: _relatedPlayerId,
                decoration: InputDecoration(
                  labelText: _type == MatchEventType.substitution
                      ? 'Giren oyuncu'
                      : _type == MatchEventType.penaltySaved
                          ? 'Penaltıyı kullanan (opsiyonel)'
                          : 'Kaleci (opsiyonel)',
                  prefixIcon: const Icon(Icons.people_alt_outlined),
                ),
                items: relatedCandidates
                    .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name)))
                    .toList(),
                onChanged: (value) => setState(() => _relatedPlayerId = value),
              ),
            ],
            if (_type == MatchEventType.injury ||
                _type == MatchEventType.substitution) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                maxLength: 160,
                decoration: const InputDecoration(
                  labelText: 'Not (opsiyonel)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: scorer == null
                    ? null
                    : () {
                        final minute = int.tryParse(_minuteController.text.trim());
                        if (minute == null ||
                            minute < 1 ||
                            minute > widget.match.durationMinutes) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Dakika 1-${widget.match.durationMinutes} arasında olmalı.',
                              ),
                            ),
                          );
                          return;
                        }
                        Player? assist;
                        if (_type.allowsAssist && _assistId != null) {
                          assist = assists.where((p) => p.id == _assistId).firstOrNull;
                        }
                        Player? related;
                        if (_type.supportsRelatedPlayer && _relatedPlayerId != null) {
                          related = relatedCandidates
                              .where((p) => p.id == _relatedPlayerId)
                              .firstOrNull;
                        }
                        Navigator.pop(
                          context,
                          MatchEvent(
                            type: _type,
                            clientEventId:
                                '${DateTime.now().microsecondsSinceEpoch}-${scorer.id}',
                            playerId: scorer.id,
                            playerName: scorer.name,
                            team: _team,
                            minute: minute,
                            assistPlayerId: assist?.id,
                            assistPlayerName: assist?.name,
                            relatedPlayerId: related?.id,
                            relatedPlayerName: related?.name,
                            note: _noteController.text.trim().isEmpty
                                ? null
                                : _noteController.text.trim(),
                          ),
                        );
                      },
                icon: const Icon(Icons.add),
                label: const Text('Olayı Kaydet'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
