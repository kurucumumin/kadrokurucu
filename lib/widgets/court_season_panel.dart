import 'package:flutter/material.dart';
import '../models/sport_type.dart';
import '../services/court_game_repository.dart';
import 'court_player_insights.dart';

class CourtSeasonPanel extends StatefulWidget {
  const CourtSeasonPanel({super.key,required this.sport,required this.repository});
  final SportType sport;
  final CourtGameRepository repository;
  @override State<CourtSeasonPanel> createState()=>_CourtSeasonPanelState();
}
class _CourtSeasonPanelState extends State<CourtSeasonPanel>{
  int _year=DateTime.now().year;
  int _generation=0;
  List<Map<String,dynamic>>? _rows;
  bool _busy=false;
  String? _error;
  @override void initState(){super.initState();_load();}
  Future<void> _load()async{
    final generation=++_generation;final year=_year;
    setState((){_busy=true;_error=null;_rows=null;});
    try{
      final rows=<Map<String,dynamic>>[];
      for(var offset=0;;offset+=50){
        final page=await widget.repository.client.from('court_matches').select('id,roster_a,roster_b,events,score_a,score_b,sets_a,sets_b').eq('sport_code',widget.sport.name).eq('status','completed').gte('created_at',DateTime(year).toUtc().toIso8601String()).lt('created_at',DateTime(year+1).toUtc().toIso8601String()).order('created_at').order('id').range(offset,offset+49);
        if(!mounted||generation!=_generation)return;
        rows.addAll(page);if(page.length<50)break;
      }
      if(mounted&&generation==_generation)setState(()=>_rows=rows);
    }catch(_){if(mounted&&generation==_generation)setState(()=>_error='Sezon bilgileri alınamadı.');}
    finally{if(mounted&&generation==_generation)setState(()=>_busy=false);}
  }
  @override Widget build(BuildContext context){
    final totals=<int,Map<String,dynamic>>{};
    for(final m in _rows??<Map<String,dynamic>>[]){
      for(final team in ['a','b']){
        final other=team=='a'?'b':'a';final prefix=widget.sport==SportType.basketball?'score':'sets';
        final win=(m['${prefix}_$team'] as num)>(m['${prefix}_$other'] as num);
        for(final p in m['roster_$team'] as List){final id=(p['id'] as num).toInt();final t=totals.putIfAbsent(id,()=>{'name':p['name'],'matches':0,'wins':0,'points':0});t['matches']=(t['matches'] as int)+1;if(win)t['wins']=(t['wins'] as int)+1;}
      }
      for(final e in m['events'] as List){final id=(e['player_id'] as num?)?.toInt();final t=totals[id];if(t!=null)t['points']=(t['points'] as int)+(e['points'] as num).toInt();}
    }
    final ranked=totals.values.toList()..sort((a,b)=>(b['points'] as int).compareTo(a['points'] as int));
    return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(gradient:LinearGradient(colors:[widget.sport.start,widget.sport.end]),borderRadius:BorderRadius.circular(16)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('SEZON · SAYI LİDERLERİ',style:TextStyle(color:Colors.white,letterSpacing:1,fontWeight:FontWeight.bold)),Text('${widget.sport.label} $_year',style:const TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.w900)),Text('${_rows?.length??0} tamamlanan maç',style:const TextStyle(color:Colors.white))])),
      Row(children:[IconButton(onPressed:(){setState(()=>_year--);_load();},icon:const Icon(Icons.chevron_left)),Expanded(child:Text('$_year',textAlign:TextAlign.center)),IconButton(onPressed:_year>=DateTime.now().year?null:(){setState(()=>_year++);_load();},icon:const Icon(Icons.chevron_right)),IconButton(onPressed:_busy?null:_load,icon:const Icon(Icons.refresh))]),
      if(_busy)const LinearProgressIndicator(),if(_error!=null)Text(_error!),
      if(!_busy&&_error==null&&ranked.isEmpty)const Text('Bu yılda tamamlanan maç yok.'),
      for(var i=0;i<ranked.length;i++)ListTile(dense:true,leading:CircleAvatar(child:Text('${i+1}')),title:Text('${ranked[i]['name']}'),subtitle:Text('${ranked[i]['matches']} maç · ${ranked[i]['wins']} galibiyet${(ranked[i]['points'] as int)>=100?' · 🏅 100 sayı':''}'),trailing:Text('${ranked[i]['points']} sayı',style:const TextStyle(fontWeight:FontWeight.bold))),
      if (!_busy && _error == null && _rows != null) CourtPlayerInsights(key: ValueKey('${widget.sport.name}-$_year'), sport: widget.sport, matches: _rows!),
      const Text('Sezon, maçın oluşturulduğu yıla göre hesaplanır.',style:TextStyle(fontSize:11)),
    ])));
  }
}
