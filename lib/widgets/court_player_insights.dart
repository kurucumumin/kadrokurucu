import 'package:flutter/material.dart';
import '../models/sport_type.dart';

/// Uses completed matches from the existing season query (not football data).
class CourtPlayerInsights extends StatefulWidget {
  const CourtPlayerInsights({super.key, required this.sport, required this.matches});
  final SportType sport;
  final List<Map<String, dynamic>> matches;
  @override State<CourtPlayerInsights> createState() => _CourtPlayerInsightsState();
}
class _CourtPlayerInsightsState extends State<CourtPlayerInsights> {
  int? _first, _second;
  bool get _basketball => widget.sport == SportType.basketball;
  @override Widget build(BuildContext context) {
    final names = <int, String>{};
    final rows = <int, List<({int points, bool won, int special})>>{};
    for (final m in widget.matches) {
      for (final team in ['a', 'b']) {
        final other = team == 'a' ? 'b' : 'a';
        final prefix = _basketball ? 'score' : 'sets';
        final won = (m['${prefix}_$team'] as num) > (m['${prefix}_$other'] as num);
        for (final p in m['roster_$team'] as List) {
          final id = (p['id'] as num).toInt(); names[id] = '${p['name']}';
          final events = (m['events'] as List).where((e) => e['player_id'] == id && e['team'] == team.toUpperCase());
          final points = events.fold<int>(0, (n, e) => n + ((e['points'] as num?)?.toInt() ?? 0));
          final special = events.where((e) => e['kind'] == (_basketball ? 'assist' : 'ace')).length;
          rows.putIfAbsent(id, () => []).add((points: points, won: won, special: special));
        }
      }
    }
    if (names.isEmpty) return const SizedBox.shrink();
    final ids = names.keys.toList()..sort((a,b) => names[a]!.compareTo(names[b]!));
    final first = names.containsKey(_first) ? _first! : ids.first;
    final second = _second != first && names.containsKey(_second) ? _second : null;
    final a = rows[first]!;
    int points(int id) => rows[id]!.fold<int>(0,(n,r) => n+r.points);
    int special(int id) => rows[id]!.fold<int>(0,(n,r) => n+r.special);
    int wins(int id) => rows[id]!.where((r)=>r.won).length;
    final scheme = Theme.of(context).colorScheme;
    final specialName = _basketball ? 'Asist' : 'Ace';
    Widget selector(bool primary) => DropdownButtonFormField<int>(
      key: ValueKey('${widget.sport.name}-$primary-$first-$second'),
      value: primary ? first : second, isExpanded: true,
      decoration: InputDecoration(labelText: primary ? 'Oyuncu' : 'Karşılaştırılacak oyuncu'),
      items: [for(final id in ids) if(primary || id != first) DropdownMenuItem(value:id, child:Text(names[id]!, overflow:TextOverflow.ellipsis))],
      onChanged: (id)=>setState(() { if(primary) { _first=id; if(_second==id) _second=null; } else { _second=id; } }),
    );
    final recent = a.reversed.take(10).toList().reversed.toList();
    final maxPoints = recent.fold<int>(1,(n,r)=>r.points>n?r.points:n);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(height: 28), Text('Oyuncu performansı ve karşılaştırma',style:Theme.of(context).textTheme.titleMedium),
      selector(true), const SizedBox(height:8),
      Wrap(spacing:6, runSpacing:6, children:[
        Chip(label:Text('${a.length} maç')), Chip(label:Text('${points(first)} sayı')), Chip(label:Text('${special(first)} $specialName')),
      ]),
      const SizedBox(height:8), const Text('Son 10 tamamlanan maç · sayı katkısı'),
      SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
        for(var i=0;i<recent.length;i++) SizedBox(width:36,child:Column(children:[Text('${recent[i].points}'),Container(width:18,height:70*recent[i].points/maxPoints+2,decoration:BoxDecoration(color:scheme.primary,borderRadius:BorderRadius.circular(4))),Text('${i+1}')]))
      ])),
      const SizedBox(height:12), const Text('Sezon başarıları',style:TextStyle(fontWeight:FontWeight.w800)),
      Wrap(spacing:6,runSpacing:6,children:[
        for(final badge in [('10 maç',a.length>=10),('50 sayı',points(first)>=50),('100 sayı',points(first)>=100),('10 $specialName',special(first)>=10)])
          Chip(avatar:Icon(badge.$2?Icons.emoji_events_outlined:Icons.lock_outline,size:18,color:badge.$2?Colors.amber.shade800:null),label:Text(badge.$1)),
      ]),
      if(ids.length>1)...[const SizedBox(height:12),selector(false)],
      if(second!=null)...[
        const SizedBox(height:8),
        for(final metric in [('Maç',a.length,rows[second]!.length),('Sayı',points(first),points(second)),(specialName,special(first),special(second)),('Galibiyet',wins(first),wins(second))])
          Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[Expanded(child:Text('${metric.$2}',textAlign:TextAlign.center,style:TextStyle(color:scheme.primary,fontWeight:FontWeight.w800))),Expanded(flex:2,child:Text(metric.$1,textAlign:TextAlign.center)),Expanded(child:Text('${metric.$3}',textAlign:TextAlign.center,style:TextStyle(color:scheme.tertiary,fontWeight:FontWeight.w800)))])),
      ],
    ]);
  }
}
