import '../models/match_atmosphere.dart';
import '../widgets/match_planning_fields.dart';
import 'package:flutter/material.dart';

import '../models/attendance.dart';
import '../models/match_record.dart';
import '../models/match_live_status.dart';
import '../models/team_size.dart';
import '../services/app_controller.dart';
import '../ui/responsive.dart';
import '../widgets/match_result_dialog.dart';
import '../widgets/match_detail_dialog.dart';
import '../widgets/live_match_dialog.dart';

class MatchHistoryPage extends StatefulWidget {
  final AppController controller;
  final String? focusMatchId;
  final int focusRequestId;
  final bool isActive;

  const MatchHistoryPage({
    super.key,
    required this.controller,
    this.focusMatchId,
    this.focusRequestId = 0,
    this.isActive = true,
  });

  @override
  State<MatchHistoryPage> createState() => _MatchHistoryPageState();
}

class _MatchHistoryPageState extends State<MatchHistoryPage> {
  static const _initialMatchCount = 5;
  String _filter = 'all';
  bool _showAll = false;
  final _scrollController = ScrollController();
  int _handledFocusRequestId = -1;

  @override
  void initState() {
    super.initState();
    _scheduleFocusedMatchOpen();
  }

  @override
  void didUpdateWidget(covariant MatchHistoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      _showAll = false;
      _filter = 'all';
      _scrollToTop();
    }
    if (oldWidget.focusRequestId != widget.focusRequestId ||
        oldWidget.focusMatchId != widget.focusMatchId) {
      _scheduleFocusedMatchOpen();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  void _scheduleFocusedMatchOpen() {
    final matchId = widget.focusMatchId;
    if (matchId == null || matchId.isEmpty) return;
    if (_handledFocusRequestId == widget.focusRequestId) return;
    _handledFocusRequestId = widget.focusRequestId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      MatchRecord? match;
      for (final item in widget.controller.matches) {
        if (item.id == matchId) {
          match = item;
          break;
        }
      }
      if (match == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('İlgili maç kaydı bulunamadı.')),
        );
        return;
      }
      _showDetails(match);
    });
  }

  String _dateTime(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}.${value.month.toString().padLeft(2, '0')}.${value.year} • ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  Future<void> _planMatch() async {
    if (!widget.controller.canManageMatches) return;
    final titleController = TextEditingController();
    final venueController = TextEditingController(text: defaultMatchVenue);
    String weatherCondition = '';
    int? temperatureC;
    final notesController = TextEditingController();
    DateTime scheduled = DateTime.now().add(const Duration(days: 1));
    TeamSize teamSize = TeamSize.seven;
    int duration = 60;

    Widget planner(
      BuildContext plannerContext,
      StateSetter setLocal, {
      required bool compact,
    }) {
      Widget dateButton() => OutlinedButton.icon(
            onPressed: () async {
              final date = await showDatePicker(
                context: plannerContext,
                initialDate: scheduled,
                firstDate: DateTime.now().subtract(const Duration(days: 30)),
                lastDate: DateTime.now().add(const Duration(days: 730)),
              );
              if (date == null) return;
              setLocal(
                () => scheduled = DateTime(
                  date.year,
                  date.month,
                  date.day,
                  scheduled.hour,
                  scheduled.minute,
                ),
              );
            },
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(
              '${scheduled.day.toString().padLeft(2, '0')}.${scheduled.month.toString().padLeft(2, '0')}.${scheduled.year}',
            ),
          );

      Widget timeButton() => OutlinedButton.icon(
            onPressed: () async {
              final time = await showTimePicker(
                context: plannerContext,
                initialTime: TimeOfDay.fromDateTime(scheduled),
              );
              if (time == null) return;
              setLocal(
                () => scheduled = DateTime(
                  scheduled.year,
                  scheduled.month,
                  scheduled.day,
                  time.hour,
                  time.minute,
                ),
              );
            },
            icon: const Icon(Icons.schedule_outlined),
            label: Text(
              '${scheduled.hour.toString().padLeft(2, '0')}:${scheduled.minute.toString().padLeft(2, '0')}',
            ),
          );

      final fields = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: titleController,
            autofocus: true,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Maç adı *',
              prefixIcon: Icon(Icons.event_note_outlined),
            ),
          ),
          const SizedBox(height: 10),
          if (compact) ...[
            Row(
              children: [
                Expanded(child: dateButton()),
                const SizedBox(width: 8),
                Expanded(child: timeButton()),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<TeamSize>(
              value: teamSize,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Maç formatı'),
              items: TeamSize.values
                  .map((item) => DropdownMenuItem(value: item, child: Text(item.label)))
                  .toList(),
              onChanged: (value) => setLocal(() => teamSize = value ?? TeamSize.seven),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              value: duration,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Maç süresi'),
              items: const [40, 50, 60, 70, 90]
                  .map((value) => DropdownMenuItem(value: value, child: Text('$value dk')))
                  .toList(),
              onChanged: (value) => setLocal(() => duration = value ?? 60),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(child: dateButton()),
                const SizedBox(width: 8),
                Expanded(child: timeButton()),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<TeamSize>(
                    value: teamSize,
                    decoration: const InputDecoration(labelText: 'Format'),
                    items: TeamSize.values
                        .map((item) => DropdownMenuItem(value: item, child: Text(item.label)))
                        .toList(),
                    onChanged: (value) => setLocal(() => teamSize = value ?? TeamSize.seven),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: duration,
                    decoration: const InputDecoration(labelText: 'Süre'),
                    items: const [40, 50, 60, 70, 90]
                        .map((value) => DropdownMenuItem(value: value, child: Text('$value dk')))
                        .toList(),
                    onChanged: (value) => setLocal(() => duration = value ?? 60),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          MatchVenueField(value: venueController.text, onChanged: (v) => setLocal(() => venueController.text = v)),
          const SizedBox(height: 10),
          MatchAtmosphereFields(condition: weatherCondition, temperature: temperatureC,
            onCondition: (v) => setLocal(() => weatherCondition = v),
            onTemperature: (v) => setLocal(() => temperatureC = v)),
          const SizedBox(height: 10),
          TextField(
            controller: notesController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Maç notu (opsiyonel)',
              alignLabelWithHint: true,
            ),
          ),
        ],
      );

      void submit() {
        final title = titleController.text.trim();
        if (title.isEmpty) {
          ScaffoldMessenger.of(plannerContext).showSnackBar(
            const SnackBar(content: Text('Maç adı boş olamaz.')),
          );
          return;
        }
        Navigator.pop(
          plannerContext,
          MatchRecord(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            playedAt: scheduled,
            title: title,
            venue: venueController.text.trim(),
            notes: notesController.text.trim(),
            weatherCondition: weatherCondition,
            temperatureC: temperatureC,
            durationMinutes: duration,
            teamSizeLabel: teamSize.label,
            formationId: '',
            formationName: '',
            teamASlots: const {},
            teamBSlots: const {},
            scoreA: 0,
            scoreB: 0,
            goalsByPlayerId: const {},
            balancePercent: 100,
            teamAColorValue: 0xFF1565C0,
            teamBColorValue: 0xFFC62828,
            isCompleted: false,
          ),
        );
      }

      if (!compact) {
        return AlertDialog(
          title: const Text('Yeni Maç Planla'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(child: fields),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(plannerContext),
              child: const Text('Vazgeç'),
            ),
            FilledButton.icon(
              onPressed: submit,
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Planla'),
            ),
          ],
        );
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          4,
          18,
          18 + MediaQuery.viewInsetsOf(plannerContext).bottom,
        ),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Yeni Maç Planla',
                      style: Theme.of(plannerContext).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    onPressed: () => Navigator.pop(plannerContext),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              fields,
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: submit,
                  icon: const Icon(Icons.event_available_outlined),
                  label: const Text('Maçı Planla'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final compact = context.isCompact;
    final created = compact
        ? await showModalBottomSheet<MatchRecord>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            builder: (sheetContext) => StatefulBuilder(
              builder: (context, setLocal) => planner(
                sheetContext,
                setLocal,
                compact: true,
              ),
            ),
          )
        : await showDialog<MatchRecord>(
            context: context,
            builder: (dialogContext) => StatefulBuilder(
              builder: (context, setLocal) => planner(
                dialogContext,
                setLocal,
                compact: false,
              ),
            ),
          );

    titleController.dispose();
    venueController.dispose();
    notesController.dispose();
    if (created == null) return;
    try {
      await widget.controller.saveMatch(created);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maç planlandı. Oyuncular kendi katılım durumlarını seçebilir.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.controller.syncError ?? 'Maç planlanamadı.')),
      );
    }
  }


  Future<void> _delete(MatchRecord match) async {
    if (!widget.controller.canManageMatches) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Maç kaydını sil?'),
        content: Text('${match.title} geçmişten kaldırılacak.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton.tonal(onPressed: () => Navigator.pop(context, true), child: const Text('Sil')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.controller.deleteMatch(match.id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.controller.syncError ?? 'Maç kaydı silinemedi.')),
      );
    }
  }

  Future<void> _openLiveMatch(MatchRecord match) async {
    if (!widget.controller.canManageMatches && !match.isLive && !match.isLivePaused) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Canlı maçı yalnızca Organizatör/Admin yönetebilir.'),
        ),
      );
      return;
    }
    if (!match.hasLineup) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Önce maç kadrosunu oluşturmalısın.')),
      );
      return;
    }
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => LiveMatchDialog(
        controller: widget.controller,
        match: match,
      ),
    );
  }

  Future<void> _editResult(MatchRecord match) async {
    if (!widget.controller.canManageMatches) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Skor ve maç olaylarını yalnızca Organizatör/Admin güncelleyebilir.')),
      );
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => MatchResultDialog(controller: widget.controller, match: match),
    );
    if (!mounted || saved != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Maç sonucu, goller, asistler ve kartlar güncellendi.')),
    );
  }

  void _showDetails(MatchRecord match) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => MatchDetailDialog(
        controller: widget.controller,
        matchId: match.id,
        onEditResult: _editResult,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final matches = widget.controller.matches.where((match) {
          if (_filter == 'upcoming') return !match.isCompleted;
          if (_filter == 'completed') return match.isCompleted;
          return true;
        }).toList();
        matches.sort(MatchRecord.newestCreatedFirst);
        final visibleMatches = _showAll
            ? matches
            : matches.take(_initialMatchCount).toList();

        return ResponsivePage(
          controller: _scrollController,
          child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _hero(),
                  const SizedBox(height: 14),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'all', label: Text('Tümü')),
                      ButtonSegment(value: 'upcoming', label: Text('Planlanan')),
                      ButtonSegment(value: 'completed', label: Text('Tamamlanan')),
                    ],
                    selected: {_filter},
                    onSelectionChanged: (value) => setState(() {
                      _filter = value.first;
                      _showAll = false;
                    }),
                  ),
                  const SizedBox(height: 14),
                  if (matches.isNotEmpty) ...[
                    Text(
                      '${visibleMatches.length} / ${matches.length} maç gösteriliyor',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                  ],
                  _buildMatches(visibleMatches),
                  if (matches.length > _initialMatchCount) ...[
                    const SizedBox(height: 4),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const ValueKey('toggle-all-matches'),
                        onPressed: () {
                          setState(() => _showAll = !_showAll);
                          if (!_showAll) _scrollToTop();
                        },
                        icon: Icon(_showAll ? Icons.expand_less : Icons.expand_more),
                        label: Text(_showAll
                            ? 'Son 5 maçı göster'
                            : 'Tüm maçları göster (${matches.length})'),
                      ),
                    ),
                  ],
                ],
          ),
        );
      },
    );
  }

  Widget _hero() {
    final selected = widget.controller.selectedPlayer;
    final scheme = Theme.of(context).colorScheme;
    final compact = context.isCompact;
    final intro = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.emoji_events_outlined, size: compact ? 30 : 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Maç Merkezi',
                style: TextStyle(
                  fontSize: compact ? 19 : 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                selected == null
                    ? 'Planlanan ve tamamlanan maçlar'
                    : '${selected.name} için kişiselleştirilmiş görünüm',
              ),
            ],
          ),
        ),
      ],
    );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 16 : 20),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withOpacity(.45),
        borderRadius: BorderRadius.circular(compact ? 18 : 22),
        border: Border.all(color: scheme.primary.withOpacity(.25)),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                intro,
                if (widget.controller.canManageMatches) ...[
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _planMatch,
                    icon: const Icon(Icons.add),
                    label: const Text('Yeni Maç Planla'),
                  ),
                ],
              ],
            )
          : Row(
              children: [
                Expanded(child: intro),
                if (widget.controller.canManageMatches)
                  FilledButton.icon(
                    onPressed: _planMatch,
                    icon: const Icon(Icons.add),
                    label: const Text('Maç Planla'),
                  ),
              ],
            ),
    );
  }

  Widget _buildMatches(List<MatchRecord> matches) {
    final scheme = Theme.of(context).colorScheme;
    final selectedId = widget.controller.selectedPlayerId;
    final compact = context.isCompact;
    if (matches.isEmpty) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(compact ? 32 : 50),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Column(
          children: [
            Icon(Icons.sports_soccer_outlined, size: 44),
            SizedBox(height: 8),
            Text('Bu filtrede maç yok', style: TextStyle(fontWeight: FontWeight.w900)),
          ],
        ),
      );
    }

    Widget statusWidget(MatchRecord match) {
      if (match.isCompleted) {
        return Text(
          '${match.scoreA}-${match.scoreB}',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        );
      }
      if (match.liveStatus == MatchLiveStatus.live) {
        return ActionChip(
          visualDensity: VisualDensity.compact,
          avatar: const Icon(Icons.circle, size: 10, color: Colors.red),
          label: const Text('CANLI'), onPressed: () => _openLiveMatch(match),
        );
      }
      if (match.liveStatus == MatchLiveStatus.paused) {
        return ActionChip(visualDensity: VisualDensity.compact, avatar: const Icon(Icons.pause_circle_outline, size: 14), label: const Text('DURAKLATILDI'), onPressed: () => _openLiveMatch(match));
      }
      return Chip(
        visualDensity: VisualDensity.compact,
        label: Text(
          match.hasLineup ? 'SKOR BEKLİYOR' : 'KADRO BEKLİYOR',
          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900),
        ),
      );
    }

    Future<void> handleAction(String value, MatchRecord match) async {
      switch (value) {
        case 'live':
          await _openLiveMatch(match);
          break;
        case 'result':
          await _editResult(match);
          break;
        case 'delete':
          await _delete(match);
          break;
      }
    }

    return Column(
      children: matches.map((match) {
        final isMine = selectedId != null &&
            (match.containsPlayer(selectedId) ||
                match.attendanceByPlayerId.containsKey(selectedId));
        final attendance = selectedId == null
            ? null
            : match.attendanceByPlayerId[selectedId];

        final titleBlock = Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    match.title,
                    maxLines: compact ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  if (isMine)
                    Chip(
                      label: Text(
                        match.containsPlayer(selectedId)
                            ? 'SEN KADRODASIN'
                            : 'KATILIMIN VAR',
                        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${_dateTime(match.playedAt)} • ${match.teamSizeLabel}${match.venue.isEmpty ? '' : ' • ${match.venue}'}',
                maxLines: compact ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (attendance != null) ...[
                const SizedBox(height: 2),
                Text(
                  'Katılım: ${attendance.label}',
                  style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        );

        final adminMenu = widget.controller.canManageMatches
            ? PopupMenuButton<String>(
                tooltip: 'Maç işlemleri',
                onSelected: (value) => handleAction(value, match),
                itemBuilder: (context) => [
                  if (!match.isCompleted && match.hasLineup)
                    PopupMenuItem(
                      value: 'live',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          match.liveStatus == MatchLiveStatus.notStarted
                              ? Icons.play_circle_outline
                              : Icons.sensors,
                        ),
                        title: Text(
                          match.liveStatus == MatchLiveStatus.notStarted
                              ? 'Canlı maçı başlat'
                              : 'Canlı maçı aç',
                        ),
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'result',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.scoreboard_outlined),
                      title: Text('Skor / olaylar'),
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline),
                      title: Text('Maçı sil'),
                    ),
                  ),
                ],
                icon: const Icon(Icons.more_vert),
              )
            : const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _showDetails(match),
              child: Container(
                padding: EdgeInsets.all(compact ? 13 : 15),
                decoration: BoxDecoration(
                  color: isMine
                      ? scheme.primaryContainer.withOpacity(.35)
                      : scheme.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isMine
                        ? scheme.primary
                        : scheme.outlineVariant.withOpacity(.55),
                    width: isMine ? 1.5 : 1,
                  ),
                ),
                child: compact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor:
                                    isMine ? scheme.primary : scheme.primaryContainer,
                                child: Icon(
                                  Icons.sports_soccer,
                                  color: isMine ? scheme.onPrimary : null,
                                ),
                              ),
                              const SizedBox(width: 11),
                              titleBlock,
                              adminMenu,
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              statusWidget(match),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () => _showDetails(match),
                                icon: const Icon(Icons.chevron_right),
                                label: const Text('Detay'),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor:
                                isMine ? scheme.primary : scheme.primaryContainer,
                            child: Icon(
                              Icons.sports_soccer,
                              color: isMine ? scheme.onPrimary : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          titleBlock,
                          const SizedBox(width: 8),
                          statusWidget(match),
                          if (widget.controller.canManageMatches) ...[
                            const SizedBox(width: 4),
                            adminMenu,
                          ],
                        ],
                      ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

}
