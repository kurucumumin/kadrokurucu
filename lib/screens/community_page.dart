import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/sport_type.dart';

class CommunityPage extends StatefulWidget {
  const CommunityPage(
      {super.key,
      required this.client,
      required this.groupId,
      required this.userId});
  final SupabaseClient client;
  final String groupId, userId;
  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  List<Map<String, dynamic>> _leagues = [], _fixtures = [];
  Map<String, dynamic>? _group, _league;
  bool _busy = false;
  String? _error;
  bool get _owner => _group?['owner_id'] == widget.userId;
  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  Future<void> _run(Future<void> Function() op) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await op();
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'İşlem tamamlanamadı. Bağlantıyı ve yetkini kontrol edip yeniden dene.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    final group = await widget.client
        .from('communities')
        .select()
        .eq('id', widget.groupId)
        .maybeSingle();
    if (!mounted) return;
    final leagues = group == null
        ? <Map<String, dynamic>>[]
        : await widget.client
            .from('leagues')
            .select()
            .eq('community_id', group['id'])
            .order('name');
    final chosen = leagues.where((l) => l['id'] == _league?['id']).toList();
    final league = chosen.isEmpty ? null : chosen.first;
    final fixtures = league == null
        ? <Map<String, dynamic>>[]
        : await widget.client
            .from('league_fixtures')
            .select()
            .eq('league_id', league['id'])
            .order('played_at')
            .order('id');
    if (mounted) {
      setState(() {
        _group = group;
        _leagues = leagues;
        _league = league;
        _fixtures = fixtures;
      });
    }
  }

  Future<String?> _ask(String title, String label) async {
    var input = '';
    final value = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(title),
                content: TextFormField(
                    onChanged: (v) => input = v,
                    autofocus: true,
                    maxLength: 80,
                    decoration: InputDecoration(labelText: label)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Vazgeç')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, input.trim()),
                      child: const Text('Devam'))
                ]));
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> _newLeague() async {
    final name = await _ask('Yeni organizasyon', 'Lig / turnuva adı');
    if (name == null || !mounted) return;
    var sport = SportType.football;
    var kind = 'league';
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, change) => AlertDialog(
                    title: const Text('Organizasyon türü'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      DropdownButton<SportType>(
                          value: sport,
                          isExpanded: true,
                          items: [
                            for (final s in SportType.values)
                              DropdownMenuItem(
                                  value: s,
                                  child: Text('${s.symbol} ${s.label}'))
                          ],
                          onChanged: (v) {
                            if (v != null) change(() => sport = v);
                          }),
                      DropdownButton<String>(
                          value: kind,
                          isExpanded: true,
                          items: const [
                            DropdownMenuItem(
                                value: 'league', child: Text('Lig')),
                            DropdownMenuItem(
                                value: 'tournament', child: Text('Turnuva'))
                          ],
                          onChanged: (v) {
                            if (v != null) change(() => kind = v);
                          })
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Vazgeç')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Oluştur'))
                    ])));
    if (ok != true || !mounted) return;
    await _run(() async {
      await widget.client.from('leagues').insert({
        'community_id': _group!['id'],
        'name': name,
        'sport_code': sport.name,
        'kind': kind
      });
      await _load();
    });
  }

  Future<void> _newFixture() async {
    final a = await _ask('Yeni fikstür', 'Takım A');
    if (a == null || !mounted) return;
    final b = await _ask('Yeni fikstür', 'Takım B');
    if (b == null || !mounted) return;
    if (a.toLowerCase() == b.toLowerCase()) {
      setState(() => _error = 'İki farklı takım gerekli.');
      return;
    }
    final date = await showDatePicker(
        context: context,
        initialDate: DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime(2100));
    if (date == null || !mounted) return;
    final time =
        await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (time == null || !mounted) return;
    final played =
        DateTime(date.year, date.month, date.day, time.hour, time.minute)
            .toUtc()
            .toIso8601String();
    await _run(() async {
      await widget.client.from('league_fixtures').insert({
        'league_id': _league!['id'],
        'team_a': a,
        'team_b': b,
        'played_at': played
      });
      await _load();
    });
  }

  Future<void> _score(Map<String, dynamic> f) async {
    final a = await _ask('Sonuç gir', '${f['team_a']} skoru');
    if (a == null || !mounted) return;
    final b = await _ask('Sonuç gir', '${f['team_b']} skoru');
    if (b == null || !mounted) return;
    final x = int.tryParse(a), y = int.tryParse(b);
    if (x == null ||
        y == null ||
        x < 0 ||
        y < 0 ||
        x > 999 ||
        y > 999 ||
        (_league?['sport_code'] != 'football' && x == y)) {
      setState(() => _error =
          'Geçerli bir skor gir. Basketbol ve voleybolda beraberlik olmaz.');
      return;
    }
    await _run(() async {
      await widget.client
          .from('league_fixtures')
          .update({'score_a': x, 'score_b': y})
          .eq('id', f['id'])
          .select('id')
          .single();
      await _load();
    });
  }

  Widget _standings() {
    final teams = <String, List<int>>{};
    for (final f in _fixtures) {
      final a = f['team_a'] as String, b = f['team_b'] as String;
      final x = teams.putIfAbsent(a, () => [0, 0, 0, 0]),
          y = teams.putIfAbsent(b, () => [0, 0, 0, 0]);
      if (f['score_a'] == null) continue;
      final sa = (f['score_a'] as num).toInt(),
          sb = (f['score_b'] as num).toInt();
      x[0]++;
      y[0]++;
      x[1] += sa - sb;
      y[1] += sb - sa;
      if (sa > sb) {
        x[2]++;
        x[3] += 3;
      } else if (sb > sa) {
        y[2]++;
        y[3] += 3;
      } else {
        x[3]++;
        y[3]++;
      }
    }
    final rows = teams.entries.toList()
      ..sort((a, b) {
        final p = b.value[3].compareTo(a.value[3]);
        return p != 0 ? p : b.value[1].compareTo(a.value[1]);
      });
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Puan tablosu · amatör 3/1/0 sistemi',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  for (final e in rows)
                    ListTile(
                        dense: true,
                        title: Text(e.key),
                        subtitle: Text(
                            '${e.value[0]} maç · ${e.value[2]} galibiyet · Fark ${e.value[1]}'),
                        trailing: Text('${e.value[3]} P',
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)))
                ])));
  }

  @override
  Widget build(BuildContext context) {
    final sport = SportType.parse(_league?['sport_code'] as String?);
    return Scaffold(
        appBar: AppBar(title: const Text('Topluluklar & Ligler'), actions: [
          IconButton(
              onPressed: _busy ? null : () => _run(_load),
              icon: const Icon(Icons.refresh),
              tooltip: 'Yenile')
        ]),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                          gradient:
                              LinearGradient(colors: [sport.start, sport.end]),
                          borderRadius: BorderRadius.circular(24)),
                      child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('KADROKURUCU · COMMUNITY',
                                style: TextStyle(
                                    color: Colors.white,
                                    letterSpacing: 1,
                                    fontSize: 11)),
                            SizedBox(height: 8),
                            Text('Kendi organizasyonun',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900)),
                            Text('Özel topluluk, lig ve fikstür alanı',
                                style: TextStyle(color: Colors.white))
                          ])),
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(_error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                  if (_group != null) ...[
                    const Divider(),
                    Text('${_group!['name']} · Organizasyonlar',
                        style: Theme.of(context).textTheme.titleLarge),
                    if (_owner)
                      Wrap(spacing: 8, children: [
                        FilledButton(
                            onPressed: _busy ? null : _newLeague,
                            child: const Text('Lig / turnuva oluştur'))
                      ]),
                    for (final l in _leagues)
                      Card(
                          child: ListTile(
                              selected: l['id'] == _league?['id'],
                              leading: Text(
                                  SportType.parse(l['sport_code'] as String)
                                      .symbol,
                                  style: const TextStyle(fontSize: 24)),
                              title: Text('${l['name']}'),
                              subtitle: Text(l['kind'] == 'league'
                                  ? 'Lig'
                                  : 'Turnuva · manuel fikstür'),
                              onTap: _busy
                                  ? null
                                  : () => _run(() async {
                                        _league = l;
                                        await _load();
                                      })))
                  ],
                  if (_league != null) ...[
                    const Divider(),
                    Text('${_league!['name']} · Fikstür',
                        style: Theme.of(context).textTheme.titleLarge),
                    if (_owner)
                      FilledButton(
                          onPressed: _busy ? null : _newFixture,
                          child: const Text('Maç planla')),
                    for (final f in _fixtures)
                      Card(
                          child: ListTile(
                              title: Text('${f['team_a']} — ${f['team_b']}'),
                              subtitle: Text(
                                  DateTime.parse(f['played_at'] as String)
                                      .toLocal()
                                      .toString()
                                      .substring(0, 16)),
                              trailing: Text(f['score_a'] == null
                                  ? 'Planlandı'
                                  : '${f['score_a']} : ${f['score_b']}'),
                              onTap:
                                  !_owner || _busy ? null : () => _score(f))),
                    if (_league!['kind'] == 'league') _standings()
                  ],
                  const SizedBox(height: 16),
                  const Text(
                      'Lig fikstürü topluluğun maç takviminden ayrı tutulur. Turnuva eşleşmeleri ve skorlar elle yönetilir.',
                      style: TextStyle(fontSize: 12)),
                ]))));
  }
}
