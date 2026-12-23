import 'package:flutter/material.dart';

import '../models/match_event.dart';
import '../models/match_record.dart';
import '../models/player.dart';
import '../services/app_controller.dart';

class MatchResultDialog extends StatefulWidget {
  final AppController controller;
  final MatchRecord match;

  const MatchResultDialog({
    super.key,
    required this.controller,
    required this.match,
  });

  @override
  State<MatchResultDialog> createState() => _MatchResultDialogState();
}

class _MatchResultDialogState extends State<MatchResultDialog> {
  late int _scoreA;
  late int _scoreB;
  late List<MatchEvent> _events;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scoreA = widget.match.scoreA;
    _scoreB = widget.match.scoreB;
    _events = List<MatchEvent>.from(widget.match.events);
  }

  int _knownScoreForTeam(String team) =>
      _events.where((event) => event.scoringTeam == team).length;

  List<MapEntry<int, MatchEvent>> _eventsForPlayer(int playerId) {
    final result = <MapEntry<int, MatchEvent>>[];
    for (int i = 0; i < _events.length; i++) {
      if (_events[i].playerId == playerId) result.add(MapEntry(i, _events[i]));
    }
    return result;
  }

  Future<MatchEvent?> _eventEditor({
    required Player player,
    required String team,
    required MatchEventType type,
    MatchEvent? initial,
  }) async {
    final minuteController =
        TextEditingController(text: initial?.minute?.toString() ?? '');
    int? assistId = type.allowsAssist ? initial?.assistPlayerId : null;
    int? relatedPlayerId = type.supportsRelatedPlayer ? initial?.relatedPlayerId : null;
    final noteController = TextEditingController(text: initial?.note ?? '');
    final teammates = (team == 'A' ? widget.match.teamA : widget.match.teamB)
        .where((item) => item.id != player.id)
        .toList();
    final opposite = team == 'A' ? widget.match.teamB : widget.match.teamA;
    final relatedCandidates = type == MatchEventType.substitution
        ? teammates
        : (type == MatchEventType.penaltyMissed ||
                type == MatchEventType.penaltySaved)
            ? opposite
            : <Player>[];

    final result = await showDialog<MatchEvent>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocalState) => AlertDialog(
          title: Text('${type.label} • ${player.name}'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: minuteController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Dakika',
                    hintText: 'Örn. 27',
                    helperText:
                        '1-${widget.match.durationMinutes} dk arası. Bilinmiyorsa boş bırakabilirsin.',
                    prefixIcon: const Icon(Icons.schedule_outlined),
                  ),
                ),
                if (type == MatchEventType.penaltyGoal) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Penaltı golü oyuncunun gol istatistiğine eklenir. Asist yazılmaz.',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
                if (type == MatchEventType.ownGoal) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Kendi kalesine gol rakip takımın skoruna eklenir ve oyuncunun normal gol istatistiğine yazılmaz.',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
                if (type.allowsAssist) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: assistId,
                    decoration: const InputDecoration(
                      labelText: 'Asist (opsiyonel)',
                      prefixIcon: Icon(Icons.assistant_direction_outlined),
                    ),
                    items: [
                      const DropdownMenuItem<int>(
                        value: null,
                        child: Text('Asist yok / bilinmiyor'),
                      ),
                      ...teammates.map(
                        (item) => DropdownMenuItem<int>(
                          value: item.id,
                          child: Text(item.name),
                        ),
                      ),
                    ],
                    onChanged: (value) => setLocalState(() => assistId = value),
                  ),
                ],
                if (type.supportsRelatedPlayer) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: relatedPlayerId,
                    decoration: InputDecoration(
                      labelText: type == MatchEventType.substitution
                          ? 'Giren oyuncu'
                          : type == MatchEventType.penaltySaved
                              ? 'Penaltıyı kullanan (opsiyonel)'
                              : 'Kaleci (opsiyonel)',
                      prefixIcon: const Icon(Icons.people_alt_outlined),
                    ),
                    items: relatedCandidates
                        .map((item) => DropdownMenuItem<int>(
                              value: item.id,
                              child: Text(item.name),
                            ))
                        .toList(),
                    onChanged: (value) =>
                        setLocalState(() => relatedPlayerId = value),
                  ),
                ],
                if (type == MatchEventType.injury ||
                    type == MatchEventType.substitution) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteController,
                    maxLength: 160,
                    decoration: const InputDecoration(
                      labelText: 'Not (opsiyonel)',
                      prefixIcon: Icon(Icons.notes_outlined),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () {
                final raw = minuteController.text.trim();
                final minute = raw.isEmpty ? null : int.tryParse(raw);
                if (raw.isNotEmpty &&
                    (minute == null ||
                        minute < 1 ||
                        minute > widget.match.durationMinutes)) {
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
                if (type.allowsAssist && assistId != null) {
                  for (final item in teammates) {
                    if (item.id == assistId) assist = item;
                  }
                }
                Player? related;
                if (type.supportsRelatedPlayer && relatedPlayerId != null) {
                  for (final item in relatedCandidates) {
                    if (item.id == relatedPlayerId) related = item;
                  }
                }
                Navigator.pop(
                  context,
                  MatchEvent(
                    type: type,
                    clientEventId: initial?.clientEventId.isNotEmpty == true
                        ? initial!.clientEventId
                        : '${DateTime.now().microsecondsSinceEpoch}-${player.id}',
                    playerId: player.id,
                    playerName: player.name,
                    team: team,
                    minute: minute,
                    assistPlayerId: assist?.id,
                    assistPlayerName: assist?.name,
                    relatedPlayerId: related?.id,
                    relatedPlayerName: related?.name,
                    note: noteController.text.trim().isEmpty
                        ? null
                        : noteController.text.trim(),
                    videoPath: initial?.videoPath,
                    videoDurationSeconds: initial?.videoDurationSeconds,
                  ),
                );
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
    minuteController.dispose();
    noteController.dispose();
    return result;
  }

  Future<void> _addEvent(
    Player player,
    String team,
    MatchEventType type,
  ) async {
    final event = await _eventEditor(player: player, team: team, type: type);
    if (event == null || !mounted) return;
    setState(() => _events.add(event));
  }

  Future<void> _editEvent(int index) async {
    final existing = _events[index];
    final selected = await showDialog<int>(context: context, builder: (context) => SimpleDialog(
      title: const Text('Olayın oyuncusunu seç'),
      children: widget.match.allPlayers.map((p) => SimpleDialogOption(onPressed: () => Navigator.pop(context, p.id), child: Text('${p.name} • ${widget.match.teamForPlayer(p.id)}${p.id == existing.playerId ? " (mevcut)" : ""}'))).toList(),
    ));
    if (selected == null || !mounted) return;
    final player = widget.match.allPlayers.where((p) => p.id == selected).firstOrNull;
    if (player == null) return;
    final team = widget.match.teamForPlayer(player.id)!;
    final assistInvalid = existing.assistPlayerId != null && (existing.assistPlayerId == selected || widget.match.teamForPlayer(existing.assistPlayerId!) != team);
    final relatedInvalid = existing.relatedPlayerId != null && (existing.relatedPlayerId == selected || (existing.type == MatchEventType.substitution ? widget.match.teamForPlayer(existing.relatedPlayerId!) != team : widget.match.teamForPlayer(existing.relatedPlayerId!) == team));
    final event = await _eventEditor(player: player, team: team, type: existing.type,
      initial: existing.copyWith(clearAssist: assistInvalid, clearRelatedPlayer: relatedInvalid));
    if (event == null || !mounted) return;
    setState(() {
      if (existing.scoringTeam != event.scoringTeam && existing.scoringTeam != null && event.scoringTeam != null) {
        if (existing.scoringTeam == 'A') { if (_scoreA > 0) _scoreA--; _scoreB++; }
        else { if (_scoreB > 0) _scoreB--; _scoreA++; }
      }
      _events[index] = event;
    });
  }

  Future<void> _save() async {
    final knownA = _knownScoreForTeam('A');
    final knownB = _knownScoreForTeam('B');
    if (knownA > _scoreA || knownB > _scoreB) {
      setState(
        () => _error =
            'Kaydedilen gol olayları maç skorundan fazla olamaz. Bilinen skor: $knownA-$knownB.',
      );
      return;
    }

    final sorted = [..._events]
      ..sort((a, b) {
        if (a.minute == null && b.minute == null) return 0;
        if (a.minute == null) return 1;
        if (b.minute == null) return -1;
        return a.minute!.compareTo(b.minute!);
      });
    final goals = <int, int>{};
    for (final event in sorted.where((item) => item.type.creditsPlayerGoal)) {
      goals[event.playerId] = (goals[event.playerId] ?? 0) + 1;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.updateMatchResult(
        widget.match.copyWith(
          scoreA: _scoreA,
          scoreB: _scoreB,
          goalsByPlayerId: goals,
          events: sorted,
          isCompleted: true,
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = widget.controller.syncError ?? 'Maç sonucu kaydedilemedi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final compact = screen.width < 600;
    final scheme = Theme.of(context).colorScheme;
    final content = _content(scheme, compact);

    if (compact) {
      return Dialog.fullscreen(
        child: SafeArea(child: content),
      );
    }

    final width = screen.width < 920 ? screen.width - 28 : 880.0;
    final height = screen.height < 820 ? screen.height - 28 : 780.0;
    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(width: width, height: height, child: content),
    );
  }

  Widget _content(ColorScheme scheme, bool compact) {
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(compact ? 14 : 18, 12, 8, 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.scoreboard_outlined, color: scheme.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Maç Sonucu ve Olaylar',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      widget.match.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _saving ? null : () => Navigator.pop(context, false),
                icon: const Icon(Icons.close),
                tooltip: 'Kapat',
              ),
            ],
          ),
        ),
        Divider(height: 1, color: scheme.outlineVariant),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              compact ? 12 : 18,
              16,
              compact ? 12 : 18,
              20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final a = _scoreStepper(
                      'Takım A',
                      _scoreA,
                      Color(widget.match.teamAColorValue),
                      (v) => setState(() => _scoreA = v),
                    );
                    final b = _scoreStepper(
                      'Takım B',
                      _scoreB,
                      Color(widget.match.teamBColorValue),
                      (v) => setState(() => _scoreB = v),
                    );
                    if (constraints.maxWidth < 620) {
                      return Column(children: [a, const SizedBox(height: 8), b]);
                    }
                    return Row(
                      children: [
                        Expanded(child: a),
                        const SizedBox(width: 10),
                        Expanded(child: b),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                Text(
                  'Maç Olayları',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  'Gol, penaltı golü, kendi kalesine gol, asist ve kartları oyuncu bazında ekleyebilirsin.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final a = _teamEvents(
                      'Takım A',
                      'A',
                      widget.match.teamA,
                      Color(widget.match.teamAColorValue),
                    );
                    final b = _teamEvents(
                      'Takım B',
                      'B',
                      widget.match.teamB,
                      Color(widget.match.teamBColorValue),
                    );
                    if (constraints.maxWidth < 720) {
                      return Column(children: [a, const SizedBox(height: 10), b]);
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: a),
                        const SizedBox(width: 10),
                        Expanded(child: b),
                      ],
                    );
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: scheme.onErrorContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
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
                ? SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined),
                      label: Text(
                        widget.match.isCompleted
                            ? 'Sonucu Güncelle'
                            : 'Maçı Tamamla',
                      ),
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed:
                            _saving ? null : () => Navigator.pop(context, false),
                        child: const Text('Vazgeç'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.save_outlined),
                        label: Text(
                          widget.match.isCompleted
                              ? 'Sonucu Güncelle'
                              : 'Maçı Tamamla',
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _scoreStepper(
    String label,
    int value,
    Color color,
    ValueChanged<int> onChanged,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: color.withOpacity(.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(.24)),
      ),
      child: Row(
        children: [
          CircleAvatar(radius: 7, backgroundColor: color),
          const SizedBox(width: 7),
          Expanded(
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text(
            '$value',
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => onChanged(value + 1),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }

  Widget _teamEvents(
    String title,
    String team,
    List<Player> players,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 3, 4, 8),
            child: Row(
              children: [
                CircleAvatar(radius: 6, backgroundColor: color),
                const SizedBox(width: 7),
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.w900, color: color),
                ),
              ],
            ),
          ),
          for (final player in players) _playerEventRow(player, team, color),
        ],
      ),
    );
  }

  Widget _playerEventRow(Player player, String team, Color color) {
    final events = _eventsForPlayer(player.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: events.isNotEmpty ? color.withOpacity(.06) : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  player.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              PopupMenuButton<MatchEventType>(
                tooltip: 'Olay ekle',
                onSelected: (type) => _addEvent(player, team, type),
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: MatchEventType.goal,
                    child: Text('⚽ Gol'),
                  ),
                  PopupMenuItem(
                    value: MatchEventType.penaltyGoal,
                    child: Text('⚽P Penaltı Golü'),
                  ),
                  PopupMenuItem(
                    value: MatchEventType.ownGoal,
                    child: Text('↩️⚽ Kendi Kalesine Gol'),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: MatchEventType.yellowCard,
                    child: Text('🟨 Sarı Kart'),
                  ),
                  PopupMenuItem(
                    value: MatchEventType.redCard,
                    child: Text('🟥 Kırmızı Kart'),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: MatchEventType.substitution,
                    child: Text('🔄 Oyuncu Değişikliği'),
                  ),
                  PopupMenuItem(
                    value: MatchEventType.injury,
                    child: Text('🩹 Sakatlık'),
                  ),
                  PopupMenuItem(
                    value: MatchEventType.penaltyMissed,
                    child: Text('❌⚽ Penaltı Kaçtı'),
                  ),
                  PopupMenuItem(
                    value: MatchEventType.penaltySaved,
                    child: Text('🧤 Penaltı Kurtardı'),
                  ),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_circle_outline, size: 17),
                      SizedBox(width: 4),
                      Text('Olay'),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (events.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: events.map((entry) {
                final event = entry.value;
                final assist = event.assistPlayerName == null
                    ? ''
                    : ' • Asist: ${event.assistPlayerName}';
                final minute = event.minute == null ? '? dk' : "${event.minute}'";
                return InputChip(
                  label: Text(
                    '${event.type.symbol} $minute • ${event.type.compactLabel}$assist',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => _editEvent(entry.key),
                  onDeleted: () => setState(() => _events.removeAt(entry.key)),
                  deleteIcon: const Icon(Icons.close, size: 16),
                  visualDensity: VisualDensity.compact,
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
