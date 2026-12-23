import 'dart:async';
import 'package:flutter/material.dart';
import '../models/match_record.dart';
import '../models/match_live_status.dart';
import '../services/app_controller.dart';

bool predictionCanOpen(MatchRecord match, DateTime now) => !match.isCompleted &&
  match.liveStatus==MatchLiveStatus.notStarted && match.liveStartedAt==null && match.liveElapsedSeconds==0 &&
  match.teamASlots.isNotEmpty && match.teamBSlots.isNotEmpty && now.isBefore(match.playedAt);

class MatchPredictionCard extends StatefulWidget {
  final AppController controller;
  final MatchRecord match;
  final bool autoRefresh;
  const MatchPredictionCard({super.key,required this.controller,required this.match,this.autoRefresh=false});
  @override State<MatchPredictionCard> createState()=>_MatchPredictionCardState();
}
class _MatchPredictionCardState extends State<MatchPredictionCard>{
  Map<String,dynamic>? data;
  bool busy=false,failed=false;
  Timer? timer;
  String? loadedUser;
  int generation=0;
  bool get ready=>widget.controller.cloudEnabled && widget.controller.isAuthenticated && widget.match.teamASlots.isNotEmpty && widget.match.teamBSlots.isNotEmpty;
  @override void initState(){super.initState();loadedUser=widget.controller.appUser?.userId;_request();timer=Timer.periodic(const Duration(seconds:15),(_){if(!mounted)return;setState((){});if(widget.autoRefresh && ready && ModalRoute.of(context)?.isCurrent==true && !busy && (data==null || data?['open']==true))unawaited(_request());});}
  @override void didUpdateWidget(covariant MatchPredictionCard oldWidget){super.didUpdateWidget(oldWidget);final user=widget.controller.appUser?.userId;if(oldWidget.match.id!=widget.match.id || loadedUser!=user || oldWidget.match.teamASlots.isNotEmpty!=widget.match.teamASlots.isNotEmpty || oldWidget.match.teamBSlots.isNotEmpty!=widget.match.teamBSlots.isNotEmpty){loadedUser=user;generation++;data=null;busy=false;failed=false;_request();}}
  @override void dispose(){timer?.cancel();super.dispose();}
  Future<void> _request([String? team]) async {
    if(!ready || busy)return;
    final g=++generation;
    setState(()=>busy=true);
    try{
      final value=await widget.controller.remoteRepository!.client.rpc('match_prediction_v311',params:{'p_match_id':widget.match.id,if(team!=null)'p_team':team});
      if(mounted && generation==g)setState((){data=Map<String,dynamic>.from(value as Map);failed=false;});
    }catch(_){
      if(mounted && generation==g){setState(()=>failed=true);if(team!=null)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Oy kaydedilemedi. Anket kapanmış olabilir. Sonuçları yenile.')));}
    }finally{if(mounted && generation==g)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final match=widget.match;
    if(match.teamASlots.isEmpty || match.teamBSlots.isEmpty)return const SizedBox.shrink();
    final scheme=Theme.of(context).colorScheme;
    final a=(data?['a'] as num?)?.toInt()??0,b=(data?['b'] as num?)?.toInt()??0,total=a+b;
    final open=ready && data?['open']==true && predictionCanOpen(match,DateTime.now());
    final mine=data?['mine'];
    Widget team(String code,int count,int colorValue){
      final color=Color(colorValue);
      final share=total==0?0.0:count/total;
      final selected=mine==code;
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[CircleAvatar(radius:8,backgroundColor:color),const SizedBox(width:8),Expanded(child:Text('Takım $code',style:const TextStyle(fontWeight:FontWeight.w800))),Text('$count oy · %${(share*100).round()}')]),
        const SizedBox(height:6),LinearProgressIndicator(value:share,minHeight:10,borderRadius:BorderRadius.circular(10),color:color,backgroundColor:scheme.surfaceContainerHighest),
        const SizedBox(height:8),OutlinedButton.icon(onPressed:open&&!busy&&!failed?()=>_request(code):null,icon:Icon(selected?Icons.check_circle:Icons.how_to_vote_outlined),label:Text(selected?'Oyun: Takım $code':'Takım $code kazanır')),
      ]);
    }
    return Card(margin:const EdgeInsets.symmetric(vertical:8),child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[Icon(Icons.how_to_vote_outlined,color:scheme.primary),const SizedBox(width:8),Expanded(child:Text('Kim kazanır?',style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w900))),IconButton(tooltip:'Oyları yenile',onPressed:ready&&!busy?()=>_request():null,icon:const Icon(Icons.refresh))]),
      Text(!ready?'Oy vermek için giriş yap.':data==null?'Maç tahminleri yükleniyor.':open?'Maç başlamadan tahminini yap!':'Oylama kapalı · Sonuçlar',style:Theme.of(context).textTheme.bodyMedium),
      const SizedBox(height:8),
      if(busy)const LinearProgressIndicator(),
      if(failed)const Text('Anket bilgisi alınamadı. Yenile butonunu kullan.'),
      if(ready && data!=null)...[
        team('A',a,match.teamAColorValue),const SizedBox(height:10),team('B',b,match.teamBColorValue),
        Text('Toplam $total oy · Hesap başına bir oy. Başlama saatine kadar veya maç başlatılana dek oy değiştirilebilir. Oylar takım tarafına bağlıdır.',style:Theme.of(context).textTheme.bodySmall),
      ],
    ])));
  }
}
