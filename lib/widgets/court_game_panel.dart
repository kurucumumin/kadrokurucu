import 'rename_match_dialog.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../models/court_game.dart';
import '../models/sport_type.dart';
import '../services/court_game_repository.dart';
import '../services/sport_catalog_repository.dart';
import 'court_mvp_panel.dart';

String _status(Map<String, dynamic> m) => switch (m['status']) {
  'live' => 'Canlı',
  'completed' => 'Tamamlandı',
  _ => 'Hazır',
};

List<CourtPlayer> _roster(Map<String, dynamic> m, String team) =>
    (m['roster_${team.toLowerCase()}'] as List)
        .map((r) => CourtPlayer.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();

String _score(Map<String, dynamic> m, bool basketball) =>
    basketball ? '${m['score_a']} : ${m['score_b']}' : '${m['sets_a']} : ${m['sets_b']}';

class CourtGamePanel extends StatefulWidget {
  const CourtGamePanel({
    super.key,
    required this.sport,
    required this.repository,
    required this.canManage,
    required this.signedIn,
  });

  final SportType sport;
  final CourtGameRepository repository;
  final bool canManage, signedIn;

  @override
  State<CourtGamePanel> createState() => _CourtGamePanelState();
}

class _CourtGamePanelState extends State<CourtGamePanel> {
  late Future<List<Map<String, dynamic>>> _matches;

  @override
  void initState() {
    super.initState();
    _matches = _load();
  }

  Future<List<Map<String, dynamic>>> _load() =>
      widget.signedIn ? widget.repository.matches(widget.sport) : Future.value([]);

  void _refresh() {
    if (mounted) setState(() => _matches = _load());
  }

  Future<void> _managePlayers() async {
    await showDialog<String>(context: context, barrierDismissible: false,
      builder: (_) => _CreateCourtDialog(sport: widget.sport, repository: widget.repository, manageOnly: true));
    _refresh();
  }

  Future<void> _create() async {
    final created = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateCourtDialog(sport: widget.sport, repository: widget.repository),
    );
    if (!mounted) return;
    _refresh();
    if (created != null) await _open(created);
  }

  Future<void> _open(String id) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CourtMatchDialog(
        sport: widget.sport,
        repository: widget.repository,
        id: id,
        canManage: widget.canManage,
      ),
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final basketball = widget.sport == SportType.basketball;
    if (!widget.signedIn) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Maçları ve canlı skorları takip etmek için hesabınla giriş yap.'),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Maç merkezi', style: Theme.of(context).textTheme.titleLarge)),
            IconButton(tooltip: 'Yenile', onPressed: _refresh, icon: const Icon(Icons.refresh)),
          ],
        ),
        if (widget.canManage) ...[
          OutlinedButton.icon(onPressed: _managePlayers, icon: const Icon(Icons.groups_outlined), label: Text('${widget.sport.label} oyuncuları')),
          FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add), label: const Text('Maç oluştur')),
        ],
        const SizedBox(height: 12),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _matches,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            if (s.hasError) {
              return Card(
                child: ListTile(
                  title: const Text('Maçlar yüklenemedi'),
                  subtitle: const Text('SQL güncellemesini veya bağlantını kontrol et.'),
                  trailing: IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
                ),
              );
            }
            final rows = s.data ?? [];
            if (rows.isEmpty) {
              return const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('Henüz bu spor dalında maç yok.')));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Son 50 maç'),
                for (final m in rows)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _open(m['id'] as String),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: [widget.sport.start, widget.sport.end]),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              alignment: Alignment.center,
                              child: Text(widget.sport.symbol, style: const TextStyle(fontSize: 24)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m['title'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text('${m['players_per_team']}v${m['players_per_team']} · ${_status(m)}'),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(_score(m, basketball), style: Theme.of(context).textTheme.titleLarge),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CreateCourtDialog extends StatefulWidget {
  const _CreateCourtDialog({required this.sport, required this.repository, this.manageOnly = false});
  final bool manageOnly;

  final SportType sport;
  final CourtGameRepository repository;

  @override
  State<_CreateCourtDialog> createState() => _CreateCourtDialogState();
}

class _CreateCourtDialogState extends State<_CreateCourtDialog> {
  final _title = TextEditingController();
  final _selected = <int>{};
  final _matchPositions = <int,String>{};
  bool _choosingPosition = false;
  OverlayEntry? _selectionOverlay;
  Timer? _selectionTimer;
  List<CourtPlayer> _players = [];
  List<SportPositionOption> _positions = [];
  List<int> _formats = [];
  int _size = 0, _bestOf = 5;
  bool _loading = true, _busy = false;
  String? _error;
  CourtTeams? _teams;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _selectionTimer?.cancel();
    _selectionOverlay?.remove();
    _selectionOverlay?.dispose();
    _title.dispose();
    super.dispose();
  }

  bool get _isVolleyball => widget.sport == SportType.volleyball;

  String? _positionFor(CourtPlayer p) => p.positions.contains(_matchPositions[p.id]) ? _matchPositions[p.id] : p.position;
  int get _selectedSetterCount => _players.where((p) => _selected.contains(p.id) && _positionFor(p) == 'setter').length;
  String _positionName(String? code) {
    for (final p in _positions) { if (p.code == code) return p.label; }
    return code ?? 'Profil yok';
  }

  Future<void> _chooseMatchPosition(CourtPlayer p, bool selected, {bool edit = false}) async {
    if (_busy || _choosingPosition) return;
    if (selected && !edit && _selected.length >= _size * 2) return;
    setState(() => _choosingPosition = true);
    try {
      String? picked = p.position;
      if (selected && p.positions.length > 1) {
        picked = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(
          title: Text('${p.name} · Bu maçın mevkisi'),
          children: [for(final code in p.positions) SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, code), child: Text(_positionName(code))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç'))],
        ));
      }
      if (!mounted || (selected && picked == null)) return;
      setState(() {
        if (selected) { _selected.add(p.id); _matchPositions[p.id] = picked!; }
        else { _selected.remove(p.id); _matchPositions.remove(p.id); }
        _teams = null; _error = null;
      });
      if (!edit) {
        final count = _selected.length, total = _size * 2;
        _showSelectionFeedback(count == total ? '$count / $total · Kadro tamam!' : '$count / $total seçildi · ${total - count} oyuncu kaldı');
      }
    } finally { if (mounted) setState(() => _choosingPosition = false); }
  }

  void _showSelectionFeedback(String message) {
    _selectionTimer?.cancel();
    _selectionOverlay?.remove();
    _selectionOverlay?.dispose();
    final colors = Theme.of(context).colorScheme;
    final entry = OverlayEntry(builder: (_) => Positioned(left: 16, right: 16, bottom: 20,
      child: SafeArea(child: IgnorePointer(child: Align(alignment: Alignment.bottomCenter,
        child: Material(elevation: 6, color: colors.inverseSurface, borderRadius: BorderRadius.circular(14),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Text(message, style: TextStyle(color: colors.onInverseSurface, fontWeight: FontWeight.w700))),
        ),
      ))),
    ));
    _selectionOverlay = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
    _selectionTimer = Timer(const Duration(seconds: 2), () {
      _selectionOverlay?.remove(); _selectionOverlay?.dispose(); _selectionOverlay = null;
    });
  }

  Future<void> _load() async {
    try {
      final catalog = await SportCatalogRepository(widget.repository.client).load(widget.sport, null);
      final players = await widget.repository.players(widget.sport);
      if (!mounted) return;
      setState(() {
        _players = players;
        _positions = catalog.positions;
        _formats = catalog.formats;
        if (_formats.isNotEmpty && !_formats.contains(_size)) _size = _formats.first;
        _selected.removeWhere((id) => !players.any((p) => p.id == id && p.position != null));
        _teams = null;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Oyuncular yüklenemedi. Yeniden dene.';
        });
      }
    }
  }

  Future<void> _add() async {
    if (_busy || _positions.isEmpty) return;
    setState(() => _busy = true);
    List<CourtPlayer> directory;
    try { directory = (await widget.repository.players(widget.sport, includeUnregistered:true)).where((p)=>p.position==null).toList(); }
    catch (_) { if(mounted)setState((){_busy=false;_error='Oyuncu dizini yüklenemedi.';}); return; }
    if(!mounted)return;
    var newName = '';
    int? existingId;
    var existing = false;
    var position = _positions.first.code;
    final extra = <String>{};
    double? rating;
    final ok = await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      title:Text('${widget.sport.label} oyuncusu ekle'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Mevcut kişiye branş ekle'),value:existing,onChanged:(v)=>change(()=>existing=v)),
        if(existing)DropdownButtonFormField<int>(value:existingId,isExpanded:true,decoration:const InputDecoration(labelText:'Mevcut kişi'),items:[for(final p in directory)DropdownMenuItem(value:p.id,child:Text(p.name,overflow:TextOverflow.ellipsis))],onChanged:(v)=>change(()=>existingId=v))
        else TextFormField(initialValue:newName,maxLength:100,textCapitalization:TextCapitalization.words,decoration:const InputDecoration(labelText:'Yeni oyuncu adı'),onChanged:(v)=>change(()=>newName=v)),
        DropdownButtonFormField<String>(value:position,isExpanded:true,decoration:const InputDecoration(labelText:'Pozisyon'),items:[for(final p in _positions)DropdownMenuItem(value:p.code,child:Text(p.label,overflow:TextOverflow.ellipsis))],onChanged:(v){if(v!=null)change((){position=v;extra.remove(v);});}),
        Wrap(spacing:6,children:[for(final p in _positions.where((p)=>p.code!=position)) FilterChip(label:Text(p.label),selected:extra.contains(p.code),onSelected:(v)=>change((){if(v){extra.add(p.code);}else{extra.remove(p.code);}}))]),
        DropdownButtonFormField<double>(value:rating,isExpanded:true,decoration:const InputDecoration(labelText:'Puan (isteğe bağlı)'),items:[const DropdownMenuItem<double>(value:null,child:Text('Değerlendirilmedi')),for(var i=1;i<=10;i++)DropdownMenuItem(value:i/2,child:Text((i/2).toStringAsFixed(1)))],onChanged:(v)=>change(()=>rating=v)),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('İptal')),FilledButton(onPressed:(existing?existingId==null:newName.trim().isEmpty)?null:()=>Navigator.pop(ctx,true),child:const Text('Ekle'))],
    )));
    if(!mounted)return;
    try { if(ok==true){await widget.repository.addPlayer(widget.sport,newName,position,rating,existingId:existing?existingId:null,additionalPositions:extra.toList());await _load();} }
    catch(e){if(mounted)setState(()=>_error='Oyuncu eklenemedi. Aynı isim kayıtlıysa mevcut kişiye branş ekleyin. ($e)');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _remove(CourtPlayer p) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text('${p.name} · ${widget.sport.label}'),content:const Text('Yalnızca bu branştaki profil kaldırılır. Diğer branşlar ve geçmiş maçlar korunur.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('İptal')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Kaldır'))]));
    if(ok!=true||!mounted||_busy)return;
    setState(()=>_busy=true);
    try{await widget.repository.removeProfile(widget.sport,p.id);await _load();}catch(e){if(mounted)setState(()=>_error='Profil kaldırılamadı: $e');}finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _edit(CourtPlayer p) async {
    if (_positions.isEmpty || _busy || _choosingPosition) return;
    var pos = p.position ?? _positions.first.code;
    double? rating = p.rating;
    final extra = {...p.additionalPositions};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => AlertDialog(
          title: Text(p.name),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: pos,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Pozisyon'),
                items: [
                  for (final x in _positions)
                    DropdownMenuItem(value: x.code, child: Text(x.label, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  if (v != null) change(() { pos = v; extra.remove(v); });
                },
              ),
              const Text('Ek mevkiler'),
              Wrap(spacing: 6, children: [for(final x in _positions.where((x)=>x.code!=pos)) FilterChip(label:Text(x.label), selected:extra.contains(x.code), onSelected:(v)=>change((){if(v){extra.add(x.code);}else{extra.remove(x.code);}}))]),
              DropdownButtonFormField<double>(
                value: rating,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Puan (boş = değerlendirilmedi)'),
                items: [
                  const DropdownMenuItem<double>(value: null, child: Text('Değerlendirilmedi')),
                  for (var i = 1; i <= 10; i++) DropdownMenuItem<double>(value: i / 2, child: Text((i / 2).toStringAsFixed(1))),
                ],
                onChanged: (v) => change(() => rating = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.saveProfile(widget.sport, p, pos, rating, additionalPositions: extra.toList());
      await _load();
    } catch (_) {
      if (mounted) setState(() => _error = 'Profil kaydedilemedi. Yenile ve tekrar dene.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editDraftRoster(String team, CourtPlayer player) async {
    final teams = _teams;
    if (teams == null || _busy) return;
    final choice = await _chooseRosterChange(context, sport: widget.sport, teams: teams, team: team, outgoing: player, pool: _players);
    if (!mounted || choice == null || _teams != teams) return;
    final next = changeCourtPlayer(teams, team, player.id, choice.player, sport: widget.sport, swap: choice.swap);
    setState(() {
      _teams = next;
      _selected..clear()..addAll([...next.a, ...next.b].map((p) => p.id));
      _matchPositions..clear()..addEntries([...next.a,...next.b].where((p)=>p.position!=null).map((p)=>MapEntry(p.id,p.position!)));
      _error = null;
    });
  }

  void _generateTeams() {
    try {
      final teams = balanceCourtTeams(
        _players.where((p) => _selected.contains(p.id)).map((p) => p.withPosition(_positionFor(p)!)).toList(),
        _size,
        sport: widget.sport,
      );
      setState(() {
        _teams = teams;
        _error = null;
      });
    } catch (e) {
      setState(() {
        _teams = null;
        _error = e.toString().replaceFirst('Invalid argument(s): ', '').replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _create() async {
    if (_teams == null || _title.text.trim().isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await widget.repository.create(widget.sport, _title.text.trim(), _size, _teams!, _bestOf);
      if (mounted) Navigator.pop(context, id);
    } catch (_) {
      if (mounted) setState(() => _error = 'Maç kaydedilemedi. Bağlantıyı ve kadroyu kontrol et.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(widget.manageOnly ? '${widget.sport.symbol} ${widget.sport.label} oyuncuları' : '${widget.sport.symbol} Kadro oluştur', style: Theme.of(context).textTheme.headlineSmall)),
                    IconButton(onPressed: _busy ? null : () => Navigator.pop(context), icon: const Icon(Icons.close)),
                  ],
                ),
                if (_loading)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
                  if (_formats.isEmpty)
                    OutlinedButton(onPressed: _busy ? null : _load, child: const Text('Yenile'))
                  else ...[
                    OutlinedButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.person_add_alt_1), label: Text('${widget.sport.label} oyuncusu ekle')),
                    if (!widget.manageOnly) ...[
                    TextField(
                      controller: _title,
                      maxLength: 100,
                      enabled: !_busy,
                      decoration: const InputDecoration(labelText: 'Maç adı', border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final n in _formats)
                          ChoiceChip(
                            label: Text('${n}v$n'),
                            selected: n == _size,
                            onSelected: _busy
                                ? null
                                : (_) => setState(() {
                                      _size = n;
                                      _selected.clear();
                                      _matchPositions.clear();
                                      _teams = null;
                                      _error = null;
                                    }),
                          ),
                      ],
                    ),
                    if (_isVolleyball)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final n in [3, 5])
                            ChoiceChip(
                              label: Text('En iyi $n set'),
                              selected: n == _bestOf,
                              onSelected: _busy ? null : (_) => setState(() => _bestOf = n),
                            ),
                          Chip(
                            avatar: const Icon(Icons.sports_volleyball, size: 18),
                            label: Text('Pasör seçili: $_selectedSetterCount'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(widget.manageOnly ? 'Kayıtlı oyuncular · ${_players.length}' : 'Oyuncular · ${_selected.length}/${_size * 2}', style: Theme.of(context).textTheme.titleMedium),
                    if (!widget.manageOnly) Text(
                      _isVolleyball
                          ? 'Pozisyonu olmayan oyuncu için önce spor profili oluştur. Voleybolda her iki takımda da en az 1 pasör olacak; geri kalan dengeleme reytinge göre yapılır.'
                          : 'Pozisyonu olmayan oyuncu için önce spor profili oluştur. Puansız oyuncu dengelemede 3.0 kabul edilir.',
                    ),
                    if (_players.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Bu branşta henüz oyuncu yok.')),
                    for (final p in _players)
                      Row(
                        children: [
                          if (!widget.manageOnly) Checkbox(
                            value: _selected.contains(p.id),
                            onChanged: _busy || _choosingPosition || p.position == null
                                ? null : (v) => _chooseMatchPosition(p, v == true),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.name),
                                Text(
                                  '${_selected.contains(p.id) ? _positionName(_positionFor(p)) : p.positions.map(_positionName).join(' / ')} · ${p.rating?.toStringAsFixed(1) ?? 'Puansız'}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (!widget.manageOnly && _selected.contains(p.id) && p.positions.length > 1) IconButton(tooltip: 'Bu maçın mevkisi', onPressed: _busy || _choosingPosition ? null : () => _chooseMatchPosition(p, true, edit: true), icon: const Icon(Icons.swap_vert)),
                          IconButton(tooltip: 'Spor profilini düzenle', onPressed: _busy ? null : () => _edit(p), icon: const Icon(Icons.edit)),
                          if (widget.manageOnly) IconButton(tooltip: 'Branştan kaldır', onPressed: _busy ? null : () => _remove(p), icon: const Icon(Icons.person_remove_outlined)),
                        ],
                      ),
                    if (!widget.manageOnly) ...[
                    FilledButton(
                      onPressed: _busy || _choosingPosition || _selected.length != _size * 2 ? null : _generateTeams,
                      child: const Text('Dengeli kadro oluştur'),
                    ),
                    if (_teams != null) ...[
                      const SizedBox(height: 12),
                      _CourtView(sport: widget.sport, a: _teams!.a, b: _teams!.b,
                        onPlayerTap: _busy ? null : _editDraftRoster, showTapHint: true),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Chip(label: Text('Güç toplamı: ${_teams!.strengthA.toStringAsFixed(1)} / ${_teams!.strengthB.toStringAsFixed(1)}')),
                          if (_isVolleyball)
                            Chip(
                              avatar: const Icon(Icons.check_circle_outline, size: 18),
                              label: Text('Pasör: ${_teams!.a.where((p) => p.position == 'setter').length} / ${_teams!.b.where((p) => p.position == 'setter').length}'),
                            ),
                        ],
                      ),
                      FilledButton(onPressed: _busy || _title.text.trim().isEmpty ? null : _create, child: Text(_busy ? 'Kaydediliyor…' : 'Maçı kaydet')),
                    ],
                    ],
                  ],
                ],
              ],
            ),
          ),
        ),
      );
}


class _RosterChoice {
  const _RosterChoice(this.player, this.swap);
  final CourtPlayer player;
  final bool swap;
}

Future<_RosterChoice?> _chooseRosterChange(BuildContext context, {
  required SportType sport, required CourtTeams teams, required String team,
  required CourtPlayer outgoing, required List<CourtPlayer> pool,
}) {
  final other = team == 'A' ? teams.b : teams.a;
  final used = {...teams.a.map((p) => p.id), ...teams.b.map((p) => p.id)};
  bool allowed(CourtPlayer p, bool swap) {
    try {
      changeCourtPlayer(teams, team, outgoing.id, p, sport: sport, swap: swap);
      return true;
    } on ArgumentError { return false; }
  }
  final swaps = other.where((p) => allowed(p, true)).toList();
  final reserves = pool.where((p) => !used.contains(p.id) && p.position != null && allowed(p, false)).toList();
  Widget option(BuildContext ctx, CourtPlayer p, bool swap) => ListTile(
    leading: Icon(swap ? Icons.swap_horiz : Icons.person_add_alt_1),
    title: Text(p.name),
    subtitle: Text('${_courtPositionLabel(p)} · ${p.strength.toStringAsFixed(1)}'),
    onTap: () => Navigator.pop(ctx, _RosterChoice(p, swap)),
  );
  return showDialog<_RosterChoice>(context: context, builder: (ctx) => AlertDialog(
    title: Text('${outgoing.name} · Takım $team'),
    content: SizedBox(width: 400, child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Karşı takımla takas', style: Theme.of(ctx).textTheme.titleMedium),
        if (swaps.isEmpty) const Text('Uygun takas yok.'),
        for (final p in swaps) option(ctx, p, true),
        const Divider(),
        Text('Yedek oyuncuyla değiştir', style: Theme.of(ctx).textTheme.titleMedium),
        if (reserves.isEmpty) const Text('Uygun yedek yok.'),
        for (final p in reserves) option(ctx, p, false),
        if (sport == SportType.volleyball) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Pasör şartını bozan seçenekler gösterilmez.')),
      ],
    ))),
    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç'))],
  ));
}

String _courtPositionLabel(CourtPlayer p) => const {
  'pg': 'Oyun kurucu', 'sg': 'Şutör guard', 'sf': 'Kısa forvet', 'pf': 'Uzun forvet', 'c': 'Pivot',
  'setter': 'Pasör', 'opposite': 'Pasör çaprazı', 'outside': 'Smaçör', 'middle': 'Orta oyuncu', 'libero': 'Libero',
}[p.position] ?? p.position ?? 'Pozisyon yok';

class _CourtView extends StatelessWidget {
  const _CourtView({
    required this.sport,
    required this.a,
    required this.b,
    this.onPlayerTap,
    this.showTapHint = false,
  });

  final SportType sport;
  final List<CourtPlayer> a, b;
  final void Function(String team, CourtPlayer player)? onPlayerTap;
  final bool showTapHint;

  bool get _basketball => sport == SportType.basketball;

  List<Offset> _slots(int n) {
    if (_basketball) {
      return n == 3
          ? const [Offset(.36, .48), Offset(.17, .26), Offset(.17, .74)]
          : const [Offset(.38, .5), Offset(.27, .20), Offset(.27, .80), Offset(.12, .27), Offset(.12, .67)];
    }
    if (n == 2) return const [Offset(.36, .5), Offset(.14, .5)];
    if (n == 4) return const [Offset(.36, .5), Offset(.26, .19), Offset(.26, .81), Offset(.12, .5)];
    return const [Offset(.36, .5), Offset(.36, .19), Offset(.36, .81), Offset(.13, .5), Offset(.13, .19), Offset(.13, .81)];
  }

  List<CourtPlayer> _ordered(List<CourtPlayer> list) {
    if (!_basketball) return volleyballCourtOrder(list);
    final order = ['pg', 'sg', 'sf', 'pf', 'c'];
    int rank(CourtPlayer p) {
      final i = order.indexOf(p.position ?? '');
      return i < 0 ? order.length : i;
    }

    return [...list]..sort((x, y) => rank(x).compareTo(rank(y)));
  }

  String _shortPosition(CourtPlayer p) {
    final code = (p.position ?? '').toLowerCase();
    return switch (code) {
      'pg' => 'PG',
      'sg' => 'SG',
      'sf' => 'SF',
      'pf' => 'PF',
      'c' => 'C',
      'setter' => 'P',
      'opposite' => 'Ç',
      'outside' => 'S',
      'middle' => 'O',
      'libero' => 'L',
      _ => code.isEmpty ? '?' : code.substring(0, 1).toUpperCase(),
    };
  }

  String _labelName(CourtPlayer p) {
    final parts = p.name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return parts.first;
  }

  String _positionLabel(CourtPlayer p) {
    final code = (p.position ?? '').toLowerCase();
    return switch (code) {
      'pg' => 'Oyun kurucu',
      'sg' => 'Şutör guard',
      'sf' => 'Kısa forvet',
      'pf' => 'Uzun forvet',
      'c' => 'Pivot',
      'setter' => 'Pasör',
      'opposite' => 'Çapraz',
      'outside' => 'Smaçör',
      'middle' => 'Orta',
      'libero' => 'Libero',
      _ => p.position ?? 'Pozisyon yok',
    };
  }

  @override
  Widget build(BuildContext context) {
    final aa = _ordered(a), bb = _ordered(b);
    final teamAColor = _basketball ? const Color(0xff9a572b) : const Color(0xff174c91);
    final teamBColor = _basketball ? const Color(0xff6e2f1b) : const Color(0xff9b3038);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _basketball ? [const Color(0xff7e4321), const Color(0xffd7a367)] : [const Color(0xff1a5d8b), const Color(0xff5ba9bf)],
            ),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: LayoutBuilder(
            builder: (context, c) {
              final vertical = !_basketball && c.maxWidth < 480;
              final height = vertical ? 540.0 : (c.maxWidth * .72).clamp(320.0, 420.0).toDouble();
              final width = c.maxWidth;
              return SizedBox(
                height: height,
                child: Stack(
                  children: [
                    Positioned.fill(child: CustomPaint(painter: _CourtLines(_basketball, vertical: vertical))),
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Row(children: [
                        _legendChip('Takım A', teamAColor),
                        if (!vertical) ...[const Spacer(), _legendChip('Takım B', teamBColor)],
                      ]),
                    ),
                    if (vertical) Positioned(bottom: 10, right: 12, child: _legendChip('Takım B', teamBColor)),
                    for (final entry in <MapEntry<String, List<CourtPlayer>>>[
                      MapEntry('A', aa),
                      MapEntry('B', bb),
                    ])
                      for (var i = 0; i < entry.value.length; i++)
                        _marker(
                          context,
                          entry.value[i],
                          _slots(entry.value.length)[i],
                          entry.key == 'B',
                          width,
                          height,
                          entry.key == 'B' ? teamBColor : teamAColor,
                          team: entry.key, vertical: vertical,
                        ),
                  ],
                ),
              );
            },
          ),
        ),
        if (showTapHint)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Karşı takımla takas veya yedek değişikliği için oyuncuya dokun.', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, c) => c.maxWidth < 480 ? Column(children: [
          _teamCard(context, aa, 'Takım A', teamAColor), const SizedBox(height: 10), _teamCard(context, bb, 'Takım B', teamBColor),
        ]) : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _teamCard(context, aa, 'Takım A', teamAColor)), const SizedBox(width: 10), Expanded(child: _teamCard(context, bb, 'Takım B', teamBColor)),
        ])),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_basketball ? 'Saha yerleşimi temsilidir.' : 'Saha yerleşimi temsilidir; pasör file önünde orta konumda, diğer oyuncular mevkilerine göre yerleştirilir. Rotasyon gösterilmez.', style: const TextStyle(fontSize: 11)),
        ),
      ],
    );
  }

  Widget _legendChip(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: .92), borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
      );

  Widget _marker(
    BuildContext context,
    CourtPlayer p,
    Offset slot,
    bool right,
    double width,
    double height,
    Color color, {
    required String team,
    required bool vertical,
  }) {
    final depth = right ? 1 - slot.dx : slot.dx;
    final x = (vertical ? slot.dy : depth) * width;
    final y = (vertical ? depth : slot.dy) * height;
    final markerWidth = vertical ? (width * .29).clamp(52.0, 95.0).toDouble() : 78.0;
    final clickable = onPlayerTap != null;

    return Positioned(
      left: (x - markerWidth / 2).clamp(0.0, width - markerWidth).toDouble(),
      top: y - 32,
      child: Tooltip(
        message: '${p.name} · ${_positionLabel(p)}',
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: clickable ? () => onPlayerTap!(team, p) : null,
          child: SizedBox(
            width: markerWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 7)],
                  ),
                  alignment: Alignment.center,
                  child: Text(_shortPosition(p), style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900)),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: .20), borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    _labelName(p),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _teamCard(BuildContext context, List<CourtPlayer> players, String name, Color color) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
                child: Text(name, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 8),
              for (final p in players)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  onTap: onPlayerTap == null ? null : () => onPlayerTap!(name.endsWith('A') ? 'A' : 'B', p),
                  leading: CircleAvatar(radius: 18, backgroundColor: color.withValues(alpha: .12), child: Text(_shortPosition(p), style: TextStyle(fontWeight: FontWeight.w800, color: color))),
                  title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${_positionLabel(p)} · ${p.rating?.toStringAsFixed(1) ?? '3.0'}'),
                  trailing: onPlayerTap == null ? null : const Icon(Icons.swap_horiz_rounded),
                ),
            ],
          ),
        ),
      );
}

class _CourtLines extends CustomPainter {
  const _CourtLines(this.basketball, {this.vertical = false});
  final bool basketball, vertical;

  @override
  void paint(Canvas c, Size s) {
    c.save();
    if (vertical) {
      c.translate(s.width, 0);
      c.rotate(1.5707963267948966);
      s = Size(s.height, s.width);
    }
    final p = Paint()
      ..color = Colors.white.withValues(alpha: .55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7;
    final r = Rect.fromLTWH(8, 8, s.width - 16, s.height - 16);
    c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(18)), p);
    c.drawLine(Offset(r.center.dx, r.top), Offset(r.center.dx, r.bottom), p);
    if (basketball) {
      c.drawCircle(r.center, r.shortestSide * .12, p);
      for (final x in [r.left, r.right - r.width * .18]) {
        c.drawRect(Rect.fromLTWH(x, r.center.dy - r.height * .17, r.width * .18, r.height * .34), p);
      }
      for (final x in [r.left + r.width * .035, r.right - r.width * .035]) {
        c.drawCircle(Offset(x, r.center.dy), r.shortestSide * .025, p);
      }
    } else {
      for (final x in [r.left + r.width / 3, r.right - r.width / 3]) {
        c.drawLine(Offset(x, r.top), Offset(x, r.bottom), p);
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _CourtLines oldDelegate) => basketball != oldDelegate.basketball || vertical != oldDelegate.vertical;
}

class _CourtMatchDialog extends StatefulWidget {
  const _CourtMatchDialog({required this.sport, required this.repository, required this.id, required this.canManage});

  final SportType sport;
  final CourtGameRepository repository;
  final String id;
  final bool canManage;

  @override
  State<_CourtMatchDialog> createState() => _CourtMatchDialogState();
}

class _CourtMatchDialogState extends State<_CourtMatchDialog> {
  Map<String, dynamic>? _m;
  bool _busy = false, _loading = false, _stale = false;
  String? _error;
  Timer? _timer;
  List<CourtPlayer> _allPlayers = const [];

  bool get _basketball => widget.sport == SportType.basketball;
  bool get _volleyball => widget.sport == SportType.volleyball;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.canManage) {
      widget.repository.players(widget.sport).then((value) {
        if (mounted) setState(() => _allPlayers = value);
      }).catchError((_) {});
    } else {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading || _busy) return;
    _loading = true;
    try {
      final m = await widget.repository.match(widget.id);
      if (mounted) {
        setState(() {
          _m = m;
          _error = null;
          _stale = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Bağlantı yok veya maç bilgisi alınamadı. Yenile.';
          _stale = true;
        });
      }
    } finally {
      _loading = false;
    }
  }

  Future<void> _action(String action, {String? team, int? player, String? kind, int? points}) async {
    if (_busy || _loading || _stale || _m == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await widget.repository.action(widget.id, (_m!['revision'] as num).toInt(), action, team: team, player: player, kind: kind, points: points);
    } catch (e) {
      error = e.toString().contains('COURT_CONFLICT')
          ? 'Başka bir organizatör maçı güncelledi. Son durum yüklendi; işlemi kontrol ederek tekrar dene.'
          : e.toString().contains('VOLLEYBALL_SETTER_REQUIRED') ? 'Her iki takımda da pasör bulunmalı. Kadroyu düzenle.' : 'İşlem kaydedilemedi. Güncel skoru kontrol et.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
    if (mounted && error != null) setState(() => _error = error);
  }

  Future<void> _event(String team, String kind, int points) async {
    if (_busy || _loading || _stale || _m == null) return;
    final roster = _roster(_m!, team);
    final allowUnknown = kind == 'score' || kind == 'point';
    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Takım $team · ${_eventLabel(kind)}'),
        children: [
          if (allowUnknown) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, -1), child: const Text('Oyuncu belirtilmedi')),
          for (final p in roster) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, p.id), child: Text(p.name)),
        ],
      ),
    );
    if (chosen != null && mounted) {
      await _action('event', team: team, player: chosen == -1 ? null : chosen, kind: kind, points: points);
    }
  }

  String _eventLabel(String k) => const {
        'score': 'Sayı',
        'point': 'Sayı',
        'assist': 'Asist',
        'rebound': 'Ribaund',
        'block': 'Blok',
        'steal': 'Top çalma',
        'foul': 'Faul',
        'turnover': 'Top kaybı',
        'ace': 'Ace',
        'spike': 'Smaç',
      }[k] ??
      k;

  Future<void> _onPlayerTap(String team, CourtPlayer player) async {
    if (!widget.canManage || _m == null || _busy || _loading || _stale || _m!['status'] != 'planned') return;
    final snapshot = _m!;
    final teams = CourtTeams(_roster(snapshot, 'A'), _roster(snapshot, 'B'));
    final revision = (snapshot['revision'] as num).toInt();
    final choice = await _chooseRosterChange(context, sport: widget.sport, teams: teams, team: team, outgoing: player, pool: _allPlayers);
    if (!mounted || choice == null || _busy || _loading || _stale) return;
    setState(() { _busy = true; _error = null; });
    String? error;
    try {
      await widget.repository.replacePlayer(matchId: widget.id, revision: revision, team: team,
        oldPlayerId: player.id, newPlayerId: choice.player.id, swap: choice.swap);
    } catch (e) {
      error = e.toString().contains('COURT_CONFLICT') ? 'Maç başka bir cihazda güncellendi. Tekrar seç.' : 'Kadro değiştirilemedi: $e';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
    if (!mounted) return;
    if (error != null) {
      setState(() => _error = error);
    } else if (!_stale) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(choice.swap
        ? '${player.name} ve ${choice.player.name} takım değiştirdi.' : '${player.name} yerine ${choice.player.name} eklendi.')));
    }
  }

  Future<void> _rename() async {
    final match = _m;
    if (match == null || _busy || _stale || !widget.canManage) return;
    final title = await askMatchTitle(context, match['title'] as String, maxLength: 100);
    if (title == null || !mounted || title == match['title']) return;
    setState(() => _busy = true);
    String? error;
    try { await widget.repository.rename(widget.id, (match['revision'] as num).toInt(), title); }
    catch (_) { error = 'Maç adı kaydedilemedi. Yenileyip tekrar deneyin.'; }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
    if (mounted && error != null) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: Text(m?['title'] as String? ?? 'Maç', style: Theme.of(context).textTheme.titleLarge)),
                  if (widget.canManage && m != null) IconButton(onPressed: _busy || _stale ? null : _rename, tooltip: 'Maç adını değiştir', icon: const Icon(Icons.edit_outlined)),
                  IconButton(onPressed: _busy ? null : _load, tooltip: 'Yenile', icon: const Icon(Icons.refresh)),
                  IconButton(onPressed: _busy ? null : () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              if (m == null && _error == null) const Center(child: CircularProgressIndicator()),
              if (m != null) ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [widget.sport.start, widget.sport.end]),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    children: [
                      Text('${widget.sport.symbol} · ${_status(m).toUpperCase()} · ${m['period']}. ${_basketball ? 'Periyot' : 'Set'}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      Text(_score(m, _basketball), style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w900)),
                      Text('${m['period_a']} : ${m['period_b']}  ${_basketball ? 'periyot sayısı' : 'set sayısı'}', style: const TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
                if (!widget.canManage) const Padding(padding: EdgeInsets.all(8), child: Text('İzleyici modu · 5 saniyede bir yenilenir.')),
                if (_stale) const Card(child: Padding(padding: EdgeInsets.all(12), child: Text('Son alınan skor gösteriliyor. Yenilemeden değişiklik yapılamaz.'))),
                if (widget.canManage && !_stale && m['status'] == 'planned') ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(onPressed: _busy ? null : () => _action('start'), icon: const Icon(Icons.play_arrow), label: const Text('Maçı başlat')),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _volleyball
                            ? 'Takas veya yedek değişikliği için listeden ya da saha üzerinden oyuncuya dokun. Pasör değişiminde takımda en az bir pasör kalması korunur.'
                            : 'Takas veya yedek değişikliği için listeden ya da saha üzerinden oyuncuya dokun.',
                      ),
                    ),
                  ),
                ],
                if (widget.canManage && !_stale && m['status'] == 'live') ...[
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _controls('A')),
                      const SizedBox(width: 10),
                      Expanded(child: _controls('B')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(_basketball ? 'Canlı skor ve oyuncu istatistikleri bu panelden işlenir.' : 'Canlı set skoru ve oyuncu istatistikleri bu panelden işlenir.'),
                    ),
                  ),
                  if (_basketball)
                    Wrap(
                      spacing: 8,
                      children: [
                        if ((m['period'] as num) < 4 || m['score_a'] == m['score_b'])
                          OutlinedButton(onPressed: _busy ? null : () => _action('next'), child: Text((m['period'] as num) >= 4 ? 'Uzatma' : 'Sonraki periyot')),
                        if ((m['period'] as num) >= 4 && m['score_a'] != m['score_b'])
                          FilledButton(onPressed: _busy ? null : () => _action('finish'), child: const Text('Maçı bitir')),
                      ],
                    ),
                ],
                if (m['status'] == 'completed') CourtMvpPanel(key: ValueKey(m['id']), client: widget.repository.client, match: m),
                const SizedBox(height: 12),
                _CourtView(
                  sport: widget.sport,
                  a: _roster(m, 'A'),
                  b: _roster(m, 'B'),
                  onPlayerTap: widget.canManage && !_busy && !_stale && m['status'] == 'planned' ? _onPlayerTap : null,
                  showTapHint: widget.canManage && m['status'] == 'planned',
                ),
                const SizedBox(height: 12),
                if (m['status'] == 'planned') Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('Güç toplamı: ${CourtTeams(_roster(m, 'A'), _roster(m, 'B')).strengthA.toStringAsFixed(1)} / ${CourtTeams(_roster(m, 'A'), _roster(m, 'B')).strengthB.toStringAsFixed(1)}')),
                Text(_basketball ? 'Periyot sonuçları' : 'Set sonuçları', style: Theme.of(context).textTheme.titleMedium),
                Wrap(spacing: 8, children: [for (final r in (m['periods'] as List)) Chip(label: Text('${r['period']}. · ${r['a']} : ${r['b']}'))]),
                const SizedBox(height: 12),
                Text('Maç içi oyuncu istatistikleri', style: Theme.of(context).textTheme.titleMedium),
                for (final p in [..._roster(m, 'A'), ..._roster(m, 'B')]) _playerStats(context, p, m['events'] as List),
                const SizedBox(height: 12),
                Text('Son maç olayları', style: Theme.of(context).textTheme.titleMedium),
                for (final e in (m['events'] as List).reversed.take(20))
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(child: Text((e['team'] as String?) ?? '?')),
                    title: Text('${e['player_name'] ?? 'Takım ${e['team']}'} · ${_eventLabel(e['kind'] as String)}${e['points'] == 0 ? '' : ' +${e['points']}'}'),
                    subtitle: Text('${e['period']}. ${_basketball ? 'Periyot' : 'Set'} · Takım ${e['team']}'),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(String t) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Takım $t', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (_basketball) ...[
                for (final pts in [1, 2, 3]) OutlinedButton(onPressed: _busy ? null : () => _event(t, 'score', pts), child: Text('+$pts Sayı')),
                for (final k in ['assist', 'rebound', 'block', 'steal', 'foul', 'turnover']) TextButton(onPressed: _busy ? null : () => _event(t, k, 0), child: Text(_eventLabel(k))),
              ] else ...[
                for (final k in ['point', 'ace', 'spike', 'block']) OutlinedButton(onPressed: _busy ? null : () => _event(t, k, 1), child: Text('+1 ${_eventLabel(k)}')),
              ],
            ],
          ),
        ),
      );

  Widget _playerStats(BuildContext context, CourtPlayer p, List events) {
    final own = events.where((e) => e['player_id'] == p.id);
    final pts = own.fold<int>(0, (sum, e) => sum + (e['points'] as num).toInt());
    final kinds = _basketball ? ['assist', 'rebound', 'block', 'steal', 'foul', 'turnover'] : ['ace', 'spike', 'block'];
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        dense: true,
        title: Text(p.name),
        subtitle: Text([
          _basketball ? '$pts sayı' : '$pts sayı katkısı',
          for (final k in kinds) '${own.where((e) => e['kind'] == k).length} ${_eventLabel(k)}',
        ].join(' · ')),
      ),
    );
  }
}
