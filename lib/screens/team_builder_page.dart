import 'package:flutter/material.dart';

import '../models/attendance.dart';
import '../models/formation.dart';
import '../models/match_record.dart';
import '../models/player.dart';
import '../models/position.dart';
import '../models/team_size.dart';
import '../services/app_controller.dart';
import '../ui/responsive.dart';
import '../services/team_generator.dart';
import '../widgets/balance_card.dart';
import '../widgets/football_field.dart';
import '../widgets/share_lineup_dialog.dart';
import '../widgets/star_rating_input.dart';

class TeamBuilderPage extends StatefulWidget {
  final AppController controller;

  const TeamBuilderPage({super.key, required this.controller});

  @override
  State<TeamBuilderPage> createState() => _TeamBuilderPageState();
}

class _TeamBuilderPageState extends State<TeamBuilderPage> {
  final _nameController = TextEditingController();
  final _matchTitleController = TextEditingController();
  final _venueController = TextEditingController();
  final _notesController = TextEditingController();
  final _fieldSectionKey = GlobalKey();

  Position _newPosition = Position.midfield;
  double _newRating = 3.5;
  TeamSize _teamSize = TeamSize.eight;
  Formation _formation = defaultFormationFor(TeamSize.eight);
  TeamResult? _result;
  TeamResult? _automaticResult;
  final List<TeamResult> _undoStack = [];
  String? _error;
  int _variationSeed = 0;
  int _mobileVisibleTeam = 0;
  TeamSide? _selectedSwapTeam;
  String? _selectedSwapSlot;
  String? _draftMatchId;
  DateTime? _draftCreatedAt;
  DateTime _scheduledAt = DateTime.now().add(const Duration(days: 1));
  int _durationMinutes = 60;
  bool _creatingMatch = false;
  Map<int, AttendanceStatus> _draftAttendance = {};
  Color _teamAColor = const Color(0xFF1565C0);
  Color _teamBColor = const Color(0xFFC62828);

  static const _teamColors = [
    Color(0xFF1565C0),
    Color(0xFFC62828),
    Color(0xFF6A1B9A),
    Color(0xFFF57C00),
    Color(0xFF00897B),
    Color(0xFF37474F),
  ];

  int get _requiredPlayers => _teamSize.totalPlayers;

  @override
  void dispose() {
    _nameController.dispose();
    _matchTitleController.dispose();
    _venueController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  List<Player> get _selectedPlayers => widget.controller.players
      .where((player) => player.isAvailableThisWeek)
      .toList();

  int _roleCount(TacticalRole role) => _selectedPlayers
      .where((player) => tacticalRoleForPosition(player.position) == role)
      .length;

  void _invalidateResult() {
    _result = null;
    _automaticResult = null;
    _undoStack.clear();
    _error = null;
    _selectedSwapTeam = null;
    _selectedSwapSlot = null;
  }

  Future<void> _changeTeamSize(TeamSize size) async {
    if (size == _teamSize) return;
    setState(() {
      _teamSize = size;
      _formation = defaultFormationFor(size);
      _invalidateResult();
    });
    if (_selectedPlayers.length > size.totalPlayers) {
      await widget.controller.trimAvailability(size.totalPlayers);
      if (mounted) _toast('Seçili oyuncu sayısı ${size.totalPlayers} kişiye indirildi.');
    }
  }

  void _changeFormation(Formation formation) {
    if (formation.id == _formation.id) return;
    setState(() {
      _formation = formation;
      _invalidateResult();
    });
  }

  Future<void> _togglePlayer(Player player, bool selected) async {
    final selectedCount = _selectedPlayers.length;
    if (selected && !player.isAvailableThisWeek && selectedCount >= _requiredPlayers) {
      _toast('${_teamSize.label} için en fazla $_requiredPlayers oyuncu seçebilirsin.');
      return;
    }
    await widget.controller.setAvailability(player.id, selected);
    if (mounted) setState(_invalidateResult);
  }

  Future<void> _quickAddPlayer() async {
    if (!widget.controller.canManagePlayers) {
      _toast('Oyuncu eklemek için Organizatör veya Admin hesabı gerekir.');
      return;
    }
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _toast('Oyuncu adı boş olamaz.');
      return;
    }
    if (widget.controller.hasPlayerNamed(name)) {
      _toast('Bu oyuncu zaten havuzda kayıtlı.');
      return;
    }
    final shouldSelect = _selectedPlayers.length < _requiredPlayers;
    try {
      await widget.controller.addPlayer(
        name: name,
        position: _newPosition,
        rating: _newRating,
        available: shouldSelect,
      );
      if (!mounted) return;
      setState(() {
        _nameController.clear();
        _newPosition = Position.midfield;
        _newRating = 3.5;
        _invalidateResult();
      });
      _toast(
        'Oyuncu havuza eklendi${shouldSelect ? ' ve bu maça seçildi' : ''}.',
      );
    } catch (_) {
      if (!mounted) return;
      _toast(widget.controller.syncError ?? 'Oyuncu eklenemedi.');
    }
  }

  Future<void> _generate({bool alternative = false}) async {
    final title = _matchTitleController.text.trim();
    if (title.isEmpty) {
      _toast('Önce maç adını yazmalısın.');
      return;
    }
    if (_creatingMatch) return;

    TeamResult result;
    try {
      if (alternative) _variationSeed++;
      result = TeamGenerator().generateTeams(
        _selectedPlayers,
        formation: _formation,
        variationSeed: _variationSeed,
        balancingRatings: widget.controller.balancingRatingsFor(_selectedPlayers),
      );
      setState(() {
        _result = result;
        _automaticResult = result;
        _undoStack.clear();
        _error = null;
        _selectedSwapTeam = null;
        _selectedSwapSlot = null;
        _mobileVisibleTeam = 0;
        _creatingMatch = true;
      });
    } catch (error) {
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
      return;
    }

    final matchId =
        _draftMatchId ?? DateTime.now().microsecondsSinceEpoch.toString();
    final createdAt = _draftCreatedAt ?? DateTime.now();
    final draft = MatchRecord(
      id: matchId,
      playedAt: _scheduledAt,
      venue: _venueController.text.trim(),
      notes: _notesController.text.trim(),
      durationMinutes: _durationMinutes,
      title: title,
      teamSizeLabel: _teamSize.label,
      formationId: result.formation.id,
      formationName: result.formation.name,
      teamASlots: Map<String, Player>.from(result.teamASlots),
      teamBSlots: Map<String, Player>.from(result.teamBSlots),
      scoreA: 0,
      scoreB: 0,
      goalsByPlayerId: const {},
      balancePercent: result.balancePercent,
      teamAColorValue: _teamAColor.value,
      teamBColorValue: _teamBColor.value,
      isCompleted: false,
      attendanceByPlayerId: {
        ..._draftAttendance,
        for (final player in _selectedPlayers) player.id: AttendanceStatus.going,
      },
    );

    if (widget.controller.cloudEnabled && !widget.controller.canManageMatches) {
      if (!mounted) return;
      setState(() => _creatingMatch = false);
      _scrollToResult();
      _toast('Kadro hazırlandı. Buluta maç kaydetmek için Organizatör veya Admin hesabı gerekir.');
      return;
    }

    try {
      if (_draftMatchId == null) {
        await widget.controller.saveMatch(draft);
      } else {
        await widget.controller.replaceDraftMatch(draft);
      }
      if (!mounted) return;
      setState(() {
        _draftMatchId = matchId;
        _draftCreatedAt = createdAt;
        _creatingMatch = false;
      });
      _scrollToResult();
      _toast(
        alternative
            ? 'Alternatif kadro maç kaydına işlendi.'
            : '“$title” oluşturuldu. Maç bittikten sonra Maçlar ekranından skor ve golleri girebilirsin.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _creatingMatch = false);
      _toast(widget.controller.syncError ?? 'Maç oluşturulamadı.');
    }
  }

  void _startNewMatch() {
    setState(() {
      _draftMatchId = null;
      _draftCreatedAt = null;
      _matchTitleController.clear();
      _venueController.clear();
      _notesController.clear();
      _scheduledAt = DateTime.now().add(const Duration(days: 1));
      _durationMinutes = 60;
      _result = null;
      _automaticResult = null;
      _undoStack.clear();
      _error = null;
      _selectedSwapTeam = null;
      _selectedSwapSlot = null;
      _variationSeed = 0;
      _draftAttendance = {};
    });
  }

  Future<void> _loadPlannedMatch(MatchRecord? match) async {
    if (match == null) {
      _startNewMatch();
      return;
    }
    final size = TeamSize.values.firstWhere(
      (item) => item.label == match.teamSizeLabel,
      orElse: () => TeamSize.seven,
    );
    final formation = formationsFor(size).firstWhere(
      (item) => item.id == match.formationId,
      orElse: () => defaultFormationFor(size),
    );
    await widget.controller.clearAvailability();
    final goingIds = match.attendanceByPlayerId.entries
        .where((entry) => entry.value == AttendanceStatus.going)
        .map((entry) => entry.key)
        .take(size.totalPlayers)
        .toList();
    for (final id in goingIds) {
      await widget.controller.setAvailability(id, true);
    }
    if (!mounted) return;
    setState(() {
      _draftMatchId = match.id;
      _draftCreatedAt = match.playedAt;
      _draftAttendance = Map<int, AttendanceStatus>.from(match.attendanceByPlayerId);
      _matchTitleController.text = match.title;
      _venueController.text = match.venue;
      _notesController.text = match.notes;
      _scheduledAt = match.playedAt;
      _durationMinutes = match.durationMinutes;
      _teamSize = size;
      _formation = formation;
      _result = null;
      _automaticResult = null;
      _undoStack.clear();
      _error = null;
      _variationSeed = 0;
    });
    _toast('Planlı maç yüklendi. “Geliyorum” diyen oyuncular otomatik seçildi.');
  }

  void _pushUndo() {
    final result = _result;
    if (result == null) return;
    _undoStack.add(result);
    if (_undoStack.length > 20) _undoStack.removeAt(0);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _result = _undoStack.removeLast();
      _selectedSwapTeam = null;
      _selectedSwapSlot = null;
    });
  }

  void _resetManualChanges() {
    if (_automaticResult == null) return;
    setState(() {
      _result = _automaticResult;
      _undoStack.clear();
      _selectedSwapTeam = null;
      _selectedSwapSlot = null;
    });
  }

  void _swapByTap(TeamSide team, String slotId) {
    final result = _result;
    if (result == null) return;
    if (_selectedSwapTeam == null || _selectedSwapSlot == null) {
      setState(() {
        _selectedSwapTeam = team;
        _selectedSwapSlot = slotId;
      });
      return;
    }
    if (_selectedSwapTeam == team && _selectedSwapSlot == slotId) {
      setState(() {
        _selectedSwapTeam = null;
        _selectedSwapSlot = null;
      });
      return;
    }
    if (_selectedSwapTeam != team) {
      setState(() {
        _selectedSwapTeam = team;
        _selectedSwapSlot = slotId;
      });
      return;
    }

    final first = _selectedSwapSlot!;
    _pushUndo();
    setState(() {
      _result = result.swapWithinTeam(team, first, slotId);
      _selectedSwapTeam = null;
      _selectedSwapSlot = null;
    });
  }

  void _swapByDrag(TeamSide team, String source, String target) {
    final result = _result;
    if (result == null || source == target) return;
    _pushUndo();
    setState(() {
      _result = result.swapWithinTeam(team, source, target);
      _selectedSwapTeam = null;
      _selectedSwapSlot = null;
    });
  }

  void _openShare() {
    final result = _result;
    if (result == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => ShareLineupDialog(
        result: result,
        teamAColor: _teamAColor,
        teamBColor: _teamBColor,
        title: _matchTitleController.text.trim().isEmpty ? 'Halı Saha Maçı' : _matchTitleController.text.trim(),
      ),
    );
  }

  void _scrollToResult() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final targetContext = _fieldSectionKey.currentContext;
      if (targetContext == null) return;
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutCubic,
        alignment: 0.02,
      );
    });
  }

  Future<void> _pickDate() async {
    final value = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (value == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(value.year, value.month, value.day, _scheduledAt.hour, _scheduledAt.minute);
    });
  }

  Future<void> _pickTime() async {
    final value = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (value == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(_scheduledAt.year, _scheduledAt.month, _scheduledAt.day, value.hour, value.minute);
    });
  }

  String _two(int value) => value.toString().padLeft(2, '0');
  String get _scheduledDateLabel => '${_two(_scheduledAt.day)}.${_two(_scheduledAt.month)}.${_scheduledAt.year}';
  String get _scheduledTimeLabel => '${_two(_scheduledAt.hour)}:${_two(_scheduledAt.minute)}';

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        return ResponsivePage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHero(),
              SizedBox(height: context.isCompact ? 12 : 16),
              _buildFormatCard(),
              SizedBox(height: context.isCompact ? 12 : 16),
              _buildPlayerSelectionCard(),
              if (_error != null) ...[
                const SizedBox(height: 12),
                _buildError(),
              ],
              if (_result != null) ...[
                SizedBox(height: context.isCompact ? 14 : 18),
                _buildResultSection(),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHero() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(context.isCompact ? 16 : 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primary, const Color(0xFF2E7D32)],
        ),
        borderRadius: BorderRadius.circular(context.isCompact ? 20 : 26),
        boxShadow: [BoxShadow(color: scheme.primary.withOpacity(.16), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Maç kadronu saniyeler içinde kur', style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              const Text(
                'Oyuncuları seç, taktiği belirle; KadroKurucu pozisyon, yetenek ve son form dengesine göre iki takımı hazırlasın.',
                style: TextStyle(color: Color(0xFFE8F5E9), fontWeight: FontWeight.w600, height: 1.35),
              ),
              const SizedBox(height: 16),
              const Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _HeroChip(icon: Icons.tune, text: '6v6 • 7v7 • 8v8'),
                  _HeroChip(icon: Icons.schema_outlined, text: '9 farklı taktik'),
                  _HeroChip(icon: Icons.balance, text: 'Yetenek + form dengesi'),
                  _HeroChip(icon: Icons.ios_share, text: 'PNG paylaşım'),
                ],
              ),
            ],
          );
          if (constraints.maxWidth < 700) return content;
          return Row(
            children: [
              Expanded(child: content),
              const SizedBox(width: 30),
              const Icon(Icons.sports_soccer, size: 92, color: Color(0x55FFFFFF)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFormatCard() {
    final scheme = Theme.of(context).colorScheme;
    final formations = formationsFor(_teamSize);
    return _SectionCard(
      step: '1',
      title: 'Maç Formatı ve Taktik',
      subtitle: 'Önce takım büyüklüğünü, ardından saha dizilişini seç.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Oyuncu sayısı', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: TeamSize.values.map((size) {
              return ChoiceChip(
                selected: _teamSize == size,
                label: Text(size.label, style: const TextStyle(fontWeight: FontWeight.w900)),
                avatar: const Icon(Icons.groups_2_outlined, size: 18),
                onSelected: (_) => _changeTeamSize(size),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          const Text('Taktik', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = constraints.maxWidth >= 860
                  ? (constraints.maxWidth - 16) / 3
                  : constraints.maxWidth >= 560
                      ? (constraints.maxWidth - 8) / 2
                      : constraints.maxWidth;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: formations.map((formation) {
                  final selected = formation.id == _formation.id;
                  return SizedBox(
                    width: cardWidth,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _changeFormation(formation),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 170),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: selected ? scheme.primaryContainer.withOpacity(.72) : scheme.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: selected ? scheme.primary : scheme.outlineVariant.withOpacity(.6), width: selected ? 1.6 : 1),
                        ),
                        child: Row(
                          children: [
                            Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked, color: selected ? scheme.primary : scheme.outline),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(formation.name, style: const TextStyle(fontWeight: FontWeight.w900)),
                                  Text(formation.description, style: Theme.of(context).textTheme.bodySmall),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerSelectionCard() {
    final selectedCount = _selectedPlayers.length;
    final canGenerate = selectedCount == _requiredPlayers &&
        _matchTitleController.text.trim().isNotEmpty &&
        !_creatingMatch;
    final scheme = Theme.of(context).colorScheme;
    final pendingMatches = widget.controller.matches
        .where((match) => !match.isCompleted)
        .toList()
      ..sort((a, b) => a.playedAt.compareTo(b.playedAt));
    final activeDraftId = pendingMatches.any((match) => match.id == _draftMatchId)
        ? _draftMatchId
        : null;
    final sorted = [...widget.controller.players]
      ..sort((a, b) {
        if (a.isAvailableThisWeek != b.isAvailableThisWeek) {
          return a.isAvailableThisWeek ? -1 : 1;
        }
        final selectedId = widget.controller.selectedPlayerId;
        if (selectedId != null) {
          if (a.id == selectedId && b.id != selectedId) return -1;
          if (b.id == selectedId && a.id != selectedId) return 1;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    return _SectionCard(
      step: '2',
      title: 'Bu Maçın Oyuncuları',
      subtitle: 'Kayıtlı havuzdan $_requiredPlayers oyuncu seç veya hızlıca yeni oyuncu ekle.',
      trailing: FilledButton.icon(
        onPressed: canGenerate ? () => _generate() : null,
        icon: _creatingMatch
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_awesome),
        label: Text(_draftMatchId == null
            ? '${_teamSize.label} Kadro Oluştur'
            : 'Kadroyu Güncelle'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.controller.canManageMatches && pendingMatches.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              value: activeDraftId,
              decoration: const InputDecoration(
                labelText: 'Planlı maçtan devam et (opsiyonel)',
                prefixIcon: Icon(Icons.event_available_outlined),
              ),
              items: [
                const DropdownMenuItem<String>(value: null, child: Text('Yeni maç oluştur')),
                ...pendingMatches.map((match) => DropdownMenuItem<String>(value: match.id, child: Text(match.title))),
              ],
              onChanged: (value) {
                MatchRecord? selected;
                if (value != null) {
                  for (final match in widget.controller.matches) {
                    if (match.id == value) selected = match;
                  }
                }
                _loadPlannedMatch(selected);
              },
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _matchTitleController,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Maç adı *',
              hintText: 'Örn. Perşembe 21:00 Maçı',
              prefixIcon: Icon(Icons.event_note_outlined),
              helperText: 'Kadro oluşturulduğunda maç bu isimle Maçlar ekranına kaydedilir.',
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 720;
              final date = OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(_scheduledDateLabel),
              );
              final time = OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule_outlined),
                label: Text(_scheduledTimeLabel),
              );
              final venue = TextField(
                controller: _venueController,
                decoration: const InputDecoration(
                  labelText: 'Saha / Konum',
                  hintText: 'Örn. Arena Halı Saha',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              );
              final duration = DropdownButtonFormField<int>(
                value: _durationMinutes,
                decoration: const InputDecoration(labelText: 'Maç süresi'),
                items: const [
                  DropdownMenuItem(value: 40, child: Text('40 dk')),
                  DropdownMenuItem(value: 50, child: Text('50 dk')),
                  DropdownMenuItem(value: 60, child: Text('60 dk')),
                  DropdownMenuItem(value: 70, child: Text('70 dk')),
                  DropdownMenuItem(value: 90, child: Text('90 dk')),
                ],
                onChanged: (value) => setState(() => _durationMinutes = value ?? 60),
              );
              if (narrow) {
                return Column(
                  children: [
                    Row(children: [Expanded(child: date), const SizedBox(width: 8), Expanded(child: time)]),
                    const SizedBox(height: 9),
                    venue,
                    const SizedBox(height: 9),
                    duration,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  date,
                  const SizedBox(width: 8),
                  time,
                  const SizedBox(width: 8),
                  Expanded(child: venue),
                  const SizedBox(width: 8),
                  SizedBox(width: 140, child: duration),
                ],
              );
            },
          ),
          const SizedBox(height: 9),
          TextField(
            controller: _notesController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Maç notu (opsiyonel)',
              prefixIcon: Icon(Icons.notes_outlined),
            ),
          ),
          if (_draftMatchId != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withOpacity(.45),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.primary.withOpacity(.25)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.cloud_done_outlined, size: 19),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bu maç oluşturuldu. Oyuncu/taktik değiştirip tekrar Kadro Oluştur dersen aynı maçın kadrosu güncellenir.',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(value: (selectedCount / _requiredPlayers).clamp(0.0, 1.0).toDouble(), minHeight: 9),
                ),
              ),
              const SizedBox(width: 12),
              Text('$selectedCount / $_requiredPlayers', style: TextStyle(fontWeight: FontWeight.w900, color: scheme.primary)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: TacticalRole.values.map((role) {
              final actual = _roleCount(role);
              final required = _formation.countForRole(role) * 2;
              final okay = actual == required;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: okay ? const Color(0xFFE8F5E9) : scheme.surfaceContainerHighest.withOpacity(.6),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: okay ? const Color(0xFF81C784) : scheme.outlineVariant),
                ),
                child: Text(
                  '${tacticalRoleToText(role)} $actual/$required',
                  style: TextStyle(fontWeight: FontWeight.w800, color: okay ? const Color(0xFF1B5E20) : null),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          if (widget.controller.canManagePlayers) _buildQuickAdd() else _permissionInfo(),
          const SizedBox(height: 14),
          if (sorted.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(30),
              decoration: BoxDecoration(color: scheme.surfaceContainerHighest.withOpacity(.35), borderRadius: BorderRadius.circular(16)),
              child: const Column(
                children: [
                  Icon(Icons.group_add_outlined, size: 38),
                  SizedBox(height: 8),
                  Text('Oyuncu havuzun boş', style: TextStyle(fontWeight: FontWeight.w900)),
                  Text('Yukarıdaki hızlı ekleme alanıyla oyuncuları eklemeye başlayabilirsin.'),
                ],
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 840 ? 2 : 1;
                const gap = 8.0;
                final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: sorted.map((player) => SizedBox(width: width, child: _playerChoice(player))).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _permissionInfo() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withOpacity(.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        children: [
          Icon(Icons.lock_outline, size: 19),
          SizedBox(width: 8),
          Expanded(child: Text('Oyuncu ekleme/düzenleme ve maç kaydetme yetkileri Organizatör/Admin hesaplarına açıktır. Kadro algoritmasını yine kullanabilirsin.')),
        ],
      ),
    );
  }

  Widget _buildQuickAdd() {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 4),
      leading: const Icon(Icons.person_add_alt_1),
      title: const Text('Hızlı oyuncu ekle', style: TextStyle(fontWeight: FontWeight.w900)),
      subtitle: const Text('Oyuncu havuzuna kalıcı olarak kaydedilir.'),
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 680;
            final name = TextField(controller: _nameController, decoration: const InputDecoration(labelText: 'Oyuncu adı', prefixIcon: Icon(Icons.person_outline)));
            final position = DropdownButtonFormField<Position>(
              value: _newPosition,
              decoration: const InputDecoration(labelText: 'Mevki'),
              items: Position.values.map((item) => DropdownMenuItem(value: item, child: Text(positionToText(item)))).toList(),
              onChanged: (value) => setState(() => _newPosition = value ?? Position.midfield),
            );
            if (narrow) {
              return Column(
                children: [
                  name,
                  const SizedBox(height: 9),
                  position,
                  const SizedBox(height: 12),
                  StarRatingInput(value: _newRating, onChanged: (value) => setState(() => _newRating = value)),
                  const SizedBox(height: 10),
                  SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _quickAddPlayer, icon: const Icon(Icons.add), label: const Text('Oyuncuyu Ekle'))),
                ],
              );
            }
            return Column(
              children: [
                Row(children: [Expanded(child: name), const SizedBox(width: 10), Expanded(child: position)]),
                const SizedBox(height: 12),
                Row(children: [Expanded(child: StarRatingInput(value: _newRating, onChanged: (value) => setState(() => _newRating = value))), const SizedBox(width: 10), FilledButton.icon(onPressed: _quickAddPlayer, icon: const Icon(Icons.add), label: const Text('Ekle'))]),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _playerChoice(Player player) {
    final scheme = Theme.of(context).colorScheme;
    final selected = player.isAvailableThisWeek;
    final isMe = widget.controller.selectedPlayerId == player.id;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _togglePlayer(player, !selected),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer.withOpacity(.50)
              : isMe
                  ? scheme.primaryContainer.withOpacity(.20)
                  : scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? scheme.primary.withOpacity(.65)
                : isMe
                    ? scheme.primary.withOpacity(.45)
                    : scheme.outlineVariant.withOpacity(.55),
            width: isMe ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: selected
                  ? scheme.primary
                  : isMe
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHighest,
              child: Text(
                player.name.isEmpty ? '?' : player.name[0].toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: selected
                      ? scheme.onPrimary
                      : isMe
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          player.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 6),
                        Text(
                          'SEN',
                          style: TextStyle(
                            color: scheme.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    '${positionToText(player.position)} • ★ ${player.rating.toStringAsFixed(1)} • Form ${widget.controller.formRatingForPlayer(player.id).toStringAsFixed(1)}',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            Checkbox(
              value: selected,
              onChanged: (value) => _togglePlayer(player, value ?? false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: scheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(child: Text(_error!, style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onErrorContainer))),
        ],
      ),
    );
  }

  Widget _buildResultSection() {
    final result = _result!;
    return _SectionCard(
      step: '3',
      title: 'Kadro Sonucu',
      subtitle: 'Maç kaydı oluşturuldu. Saha içi yerleşimi düzenleyebilir, maç bittikten sonra Maçlar ekranından skor ve golleri girebilirsin.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BalanceCard(result: result),
          const SizedBox(height: 12),
          _buildResultActions(),
          const SizedBox(height: 12),
          KeyedSubtree(
            key: _fieldSectionKey,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final mobile = constraints.maxWidth < 850;
              if (mobile) {
                final side = _mobileVisibleTeam == 0 ? TeamSide.a : TeamSide.b;
                return Column(
                  children: [
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 0, label: Text('Takım A')),
                        ButtonSegment(value: 1, label: Text('Takım B')),
                      ],
                      selected: {_mobileVisibleTeam},
                      onSelectionChanged: (value) => setState(() {
                        _mobileVisibleTeam = value.first;
                        _selectedSwapTeam = null;
                        _selectedSwapSlot = null;
                      }),
                    ),
                    const SizedBox(height: 10),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _fieldFor(side, key: ValueKey(side)),
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _fieldFor(TeamSide.a)),
                  const SizedBox(width: 12),
                  Expanded(child: _fieldFor(TeamSide.b)),
                ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldFor(TeamSide side, {Key? key}) {
    final result = _result!;
    return FootballField(
      key: key,
      title: side == TeamSide.a ? 'Takım A' : 'Takım B',
      formation: result.formation,
      slots: result.slotsFor(side),
      teamColor: side == TeamSide.a ? _teamAColor : _teamBColor,
      selectedSlotId: _selectedSwapTeam == side ? _selectedSwapSlot : null,
      onPlayerTap: (slot) => _swapByTap(side, slot),
      onPlayerDrop: (source, target) => _swapByDrag(side, source, target),
    );
  }

  Widget _buildResultActions() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(onPressed: _creatingMatch ? null : () => _generate(alternative: true), icon: const Icon(Icons.shuffle), label: const Text('Yeni Kadro Öner')),
        OutlinedButton.icon(onPressed: _startNewMatch, icon: const Icon(Icons.add_circle_outline), label: const Text('Yeni Maç Başlat')),
        OutlinedButton.icon(onPressed: _undoStack.isEmpty ? null : _undo, icon: const Icon(Icons.undo), label: const Text('Geri Al')),
        OutlinedButton.icon(onPressed: _automaticResult == null ? null : _resetManualChanges, icon: const Icon(Icons.restart_alt), label: const Text('Otomatik Dizilişe Dön')),
        FilledButton.icon(onPressed: _openShare, icon: const Icon(Icons.ios_share), label: const Text('Kadroyu Paylaş')),
        _colorPicker('A', _teamAColor, (color) => setState(() => _teamAColor = color)),
        _colorPicker('B', _teamBColor, (color) => setState(() => _teamBColor = color)),
      ],
    );
  }

  Widget _colorPicker(String team, Color selected, ValueChanged<Color> onChanged) {
    return PopupMenuButton<Color>(
      tooltip: 'Takım $team rengi',
      onSelected: onChanged,
      itemBuilder: (context) => _teamColors.map((color) {
        return PopupMenuItem<Color>(
          value: color,
          child: Row(children: [CircleAvatar(radius: 9, backgroundColor: color), const SizedBox(width: 9), Text(color == selected ? 'Seçili renk' : 'Bu rengi kullan')]),
        );
      }).toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(border: Border.all(color: Theme.of(context).colorScheme.outlineVariant), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [Text('Takım $team'), const SizedBox(width: 7), CircleAvatar(radius: 8, backgroundColor: selected)]),
      ),
    );
  }

}

class _SectionCard extends StatelessWidget {
  final String step;
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  const _SectionCard({required this.step, required this.title, required this.subtitle, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(context.isCompact ? 14 : 18),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(context.isCompact ? 18 : 22),
        border: Border.all(color: scheme.outlineVariant.withOpacity(.55)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(.025), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final titleBlock = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: scheme.primaryContainer,
                    child: Text(step, style: TextStyle(fontWeight: FontWeight.w900, color: scheme.onPrimaryContainer)),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 2),
                        Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              );
              if (trailing == null) return titleBlock;
              if (constraints.maxWidth < 650) {
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [titleBlock, const SizedBox(height: 12), trailing!]);
              }
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: titleBlock), const SizedBox(width: 15), trailing!]);
            },
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _HeroChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(color: Colors.white.withOpacity(.13), borderRadius: BorderRadius.circular(99), border: Border.all(color: Colors.white.withOpacity(.18))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 16, color: Colors.white), const SizedBox(width: 6), Text(text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800))]),
    );
  }
}
