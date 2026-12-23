import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CourtMvpPanel extends StatefulWidget {
  const CourtMvpPanel({super.key, required this.client, required this.match});
  final SupabaseClient client;
  final Map<String,dynamic> match;
  @override State<CourtMvpPanel> createState()=>_CourtMvpPanelState();
}
class _CourtMvpPanelState extends State<CourtMvpPanel> {
  Map<String,dynamic>? _result;
  int? _selected, _me;
  bool _hasVote=false;
  bool _busy=false;
  String? _error;
  String get _id=>widget.match['id'] as String;
  List<Map<String,dynamic>> get _players=>[...(widget.match['roster_a'] as List),...(widget.match['roster_b'] as List)].map((e)=>Map<String,dynamic>.from(e as Map)).toList();
  @override void initState(){super.initState();_load();}
  Future<void> _load() async {
    if(_busy)return;
    setState((){_busy=true;_error=null;});
    try {
      final r=await widget.client.rpc('court_mvp_result_v300',params:{'p_match':_id});
      final me=await widget.client.rpc('current_player_id');
      final vote=await widget.client.from('court_mvp_votes').select('player_id').eq('match_id',_id).maybeSingle();
      if(mounted)setState((){_result=Map<String,dynamic>.from(r as Map);_me=(me as num?)?.toInt();_selected=(vote?['player_id'] as num?)?.toInt();_hasVote=vote!=null;});
    }catch(_){if(mounted)setState(()=>_error='MVP bilgisi alınamadı.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _vote() async {
    if(_busy||_selected==null)return;
    setState((){_busy=true;_error=null;});
    try {
      if(_hasVote){await widget.client.from('court_mvp_votes').update({'player_id':_selected}).eq('match_id',_id).select('player_id').single();}else{await widget.client.from('court_mvp_votes').insert({'match_id':_id,'player_id':_selected});}
      if(mounted)setState(()=>_hasVote=true);
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Oyun kaydedildi.')));
    }catch(_){if(mounted)setState(()=>_error='Oy kaydedilemedi. Oylama kapanmış olabilir.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  @override Widget build(BuildContext context){
    final state=_result?['state'];
    final winner=_result?['winner'];
    final names=_players.where((p)=>p['id']==winner).map((p)=>p['name']).toList();
    return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[const Text('🏆',style:TextStyle(fontSize:24)),const SizedBox(width:8),Expanded(child:Text('Maçın oyuncusu · MVP',style:Theme.of(context).textTheme.titleMedium)),IconButton(onPressed:_busy?null:_load,tooltip:'MVP yenile',icon:const Icon(Icons.refresh))]),
      if(_busy)const LinearProgressIndicator(),
      if(_error!=null)Text(_error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
      if(state=='unavailable')const Text('Bu maç için oylama açılmadı.'),
      if(state=='closed')Text(names.isEmpty?'Kazanan belirlenmedi.':'Kazanan: ${names.first} · ${_result?['votes']} toplam oy'),
      if(state=='open')...[const Text('24 saat içinde oy ver. Sonuç süre bitince açıklanır.'),
        DropdownButtonFormField<int>(isExpanded:true,value:_players.any((p)=>p['id']==_selected&&p['id']!=_me)?_selected:null,items:[for(final p in _players.where((p)=>p['id']!=_me))DropdownMenuItem<int>(value:(p['id'] as num).toInt(),child:Text(p['name'] as String,overflow:TextOverflow.ellipsis))],onChanged:_busy?null:(v)=>setState(()=>_selected=v),decoration:const InputDecoration(labelText:'Oyuncu')),
        const SizedBox(height:8),FilledButton(onPressed:_busy||_selected==null?null:_vote,child:const Text('Oyumu kaydet / değiştir'))],
    ])));
  }
}
