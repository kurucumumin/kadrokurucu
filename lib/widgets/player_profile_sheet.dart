import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../models/player.dart';
import '../models/position.dart';
import '../services/app_controller.dart';
import '../services/player_profile_repository.dart';
import 'legal_consent.dart';
import 'profile_role_badge.dart';

Future<void> showPlayerProfile(BuildContext context, AppController controller, Player player) async {
  await showDialog<void>(context: context, builder: (ctx) => Dialog(
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 580, maxHeight: 760),
      child: Column(children: [
        ListTile(title: const Text('Oyuncu profili', style: TextStyle(fontWeight: FontWeight.w800)),
          trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx))),
        const Divider(height: 1),
        Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: PlayerBiographyPanel(controller:controller, player:player))),
      ]),
    ),
  ));
}

class ProfilePhoto extends StatefulWidget {
  final AppController controller;
  final int? playerId;
  final String name;
  final double radius;
  final bool editable;
  const ProfilePhoto({super.key, required this.controller, required this.playerId, required this.name, this.radius=32, this.editable=false});
  @override
  State<ProfilePhoto> createState() => _ProfilePhotoState();
}
class _ProfilePhotoState extends State<ProfilePhoto> {
  Uint8List? bytes;
  bool busy=false;
  bool failed=false;
  int generation=0;
  String? loadedUser;
  PlayerProfileRepository? get repo {
    final r=widget.controller.remoteRepository;
    return r == null || !widget.controller.isAuthenticated ? null : PlayerProfileRepository(r.client, accountId: r.currentUserId);
  }
  bool get canEdit => widget.editable && repo != null &&
    (widget.playerId == null || widget.controller.isAdmin || widget.controller.appUser?.playerId == widget.playerId);
  @override
  void initState() { super.initState(); loadedUser=widget.controller.appUser?.userId; _load(); }
  @override
  void didUpdateWidget(covariant ProfilePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    final user=widget.controller.appUser?.userId;
    if(oldWidget.playerId!=widget.playerId || oldWidget.controller!=widget.controller || loadedUser!=user) { loadedUser=user; bytes=null; failed=false; _load(); }
  }
  Future<void> _load() async {
    final n=++generation;
    final r=repo;
    if(r==null) return;
    try {
      final value=await r.photo(widget.playerId);
      if(mounted && n==generation) setState(() {bytes=value; failed=false;});
    } catch (_) { if(mounted && n==generation) setState(() => failed=true); }
  }
  void message(String value) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value))); }
  Future<void> _change({bool remove=false}) async {
    if(busy || !canEdit) return;
    final r=repo!;
    final id=widget.playerId;
    final user=widget.controller.appUser?.userId;
    setState(() => busy=true);
    try {
      if(!remove) {
        final accepted=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('Profil fotoğrafı'),
          content:Text(id==null ? 'Hesap fotoğrafını yüklemek istiyor musun?' : 'Fotoğraf giriş yapmış KadroKurucu kullanıcılarına gösterilir. Yalnızca kendine ait veya yükleme izni bulunan bir fotoğraf kullan. İstediğinde kaldırabilirsin.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Vazgeç')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Devam et'))],
        ));
        if(accepted!=true || !mounted) return;
        if(!await ensureUgcTermsAccepted(context, widget.controller, profilePhoto: true) || !mounted) return;
        final file=await FilePicker.pickFile(type:FileType.image);
        if(file==null || !mounted) return;
        if(await file.length()>5*1024*1024) throw ArgumentError('Fotoğraf en fazla 5 MB olabilir.');
        final png=await normalizeAvatar(await file.readAsBytes());
        if(!mounted || id!=widget.playerId || user!=widget.controller.appUser?.userId) return;
        await r.savePhoto(id,png);
      } else {
        final accepted=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Fotoğraf kaldırılsın mı?'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Vazgeç')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Kaldır'))]));
        if(accepted!=true || !mounted || id!=widget.playerId || user!=widget.controller.appUser?.userId) return;
        await r.savePhoto(id,null);
      }
      if(mounted) await _load();
      message(remove?'Fotoğraf kaldırıldı.':'Profil fotoğrafı güncellendi.');
    } catch (_) { message('Fotoğraf kaydedilemedi. Dosyayı ve bağlantıyı kontrol et.'); }
    finally { if(mounted) setState(()=>busy=false); }
  }
  @override
  Widget build(BuildContext context) {
    final scheme=Theme.of(context).colorScheme;
    final image=widget.controller.isAuthenticated && loadedUser==widget.controller.appUser?.userId ? bytes : null;
    return Column(mainAxisSize:MainAxisSize.min,children:[
      Stack(alignment:Alignment.bottomRight,children:[
        CircleAvatar(radius:widget.radius, backgroundColor:scheme.primaryContainer, foregroundColor:scheme.onPrimaryContainer,
          foregroundImage:image==null?null:MemoryImage(image), onForegroundImageError:image==null?null:(_,__) {},
          child:Text(widget.name.isEmpty?'?':widget.name[0].toUpperCase(),style:TextStyle(fontSize:widget.radius*.8,fontWeight:FontWeight.w900))),
        if(canEdit) Material(color:scheme.primary,shape:const CircleBorder(),child:IconButton(tooltip:'Profil resmi ekle/değiştir',visualDensity:VisualDensity.compact,
          onPressed:busy?null:()=>_change(),icon:busy?SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2,color:scheme.onPrimary)):Icon(Icons.add_a_photo_outlined,color:scheme.onPrimary,size:18))),
      ]),
      if(canEdit && image!=null) TextButton(onPressed:busy?null:()=>_change(remove:true),child:const Text('Kaldır',style:TextStyle(fontSize:12))),
      if(failed && canEdit) TextButton(onPressed:busy?null:_load,child:const Text('Tekrar yükle')),
    ]);
  }
}

class PlayerBiographyPanel extends StatefulWidget {
  final AppController controller;
  final Player player;
  const PlayerBiographyPanel({super.key,required this.controller,required this.player});
  @override
  State<PlayerBiographyPanel> createState()=>_PlayerBiographyPanelState();
}
class _PlayerBiographyPanelState extends State<PlayerBiographyPanel> {
  Map<String,dynamic> bio={},skills={};
  bool loading=true, failed=false;
  PlayerProfileRepository? get repo {
    final r=widget.controller.remoteRepository;
    return r==null || !widget.controller.isAuthenticated?null:PlayerProfileRepository(r.client, accountId: r.currentUserId);
  }
  bool get canBio=>repo!=null && (widget.controller.isAdmin || widget.controller.appUser?.playerId==widget.player.id);
  bool get canSkills=>repo!=null && widget.controller.isAdmin;
  @override
  void initState(){super.initState();_load();}
  Future<void> _load() async {
    final r=repo;
    if(r==null){if(mounted)setState(()=>loading=false);return;}
    if(mounted)setState((){loading=true;failed=false;});
    try{
      final result=await Future.wait([r.biography(widget.player.id),r.skills(widget.player.id)]);
      if(mounted)setState((){bio=result[0];skills=result[1];loading=false;});
    }catch(_){if(mounted)setState((){loading=false;failed=true;});}
  }
  Future<void> _edit(bool rating) async {
    final r=repo;if(r==null || (rating?!canSkills:!canBio))return;
    final saved=await showDialog<bool>(context:context,builder:(_)=>_ProfileEditor(repository:r,playerId:widget.player.id,ratings:rating,values:rating?skills:bio));
    if(saved==true && mounted) await _load();
  }
  String _value(Map<String,dynamic> data,String key,[String suffix=''])=>data[key]==null || data[key].toString().isEmpty?'Belirtilmedi':'${data[key]}$suffix';
  String get bmi {
    final h=bio['height_cm'],w=bio['weight_kg'];
    if(h is! num || w is! num || h<=0)return 'Belirtilmedi';
    return (w/((h/100)*(h/100))).toStringAsFixed(1);
  }
  @override
  Widget build(BuildContext context){
    final scheme=Theme.of(context).colorScheme;
    final p=widget.player;
    final foot=switch(bio['preferred_foot']){'right'=>'Sağ','left'=>'Sol','both'=>'İki ayak',_=>'Belirtilmedi'};
    final hasData=repo!=null && !loading && !failed;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:scheme.primaryContainer,borderRadius:BorderRadius.circular(20)),child:Column(children:[
        ProfilePhoto(controller:widget.controller,playerId:p.id,name:p.name,radius:44,editable:canBio),
        const SizedBox(height:8),Text(p.name,style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w900)),
        Text('${positionToText(p.position)} · Reyting ${p.rating.toStringAsFixed(1)}'),
        if(widget.controller.appUser?.playerId==p.id) ProfileRoleBadge(role:widget.controller.currentRole),
        if(hasData) Padding(padding:const EdgeInsets.only(top:10),child:Text('KadroKurucu piyasa değeri: ${_value(skills,'market_value',' ₺')}',style:const TextStyle(fontWeight:FontWeight.w800))),
      ])),
      if(repo==null) const Padding(padding:EdgeInsets.all(12),child:Text('Özgeçmiş ve fotoğraf için giriş yapmalısın.')),
      if(loading) const LinearProgressIndicator(),
      if(failed) OutlinedButton.icon(onPressed:_load,icon:const Icon(Icons.refresh),label:const Text('Profil yüklenemedi · Tekrar dene')),
      if(hasData)...[
        ListTile(contentPadding:EdgeInsets.zero,title:const Text('Oyuncu özgeçmişi',style:TextStyle(fontWeight:FontWeight.w900)),trailing:canBio?IconButton(tooltip:'Özgeçmişi düzenle',onPressed:()=>_edit(false),icon:const Icon(Icons.edit_outlined)):null),
        Wrap(spacing:8,runSpacing:8,children:[
          for(final item in {'Doğum yeri':_value(bio,'birth_place'),'Boy':_value(bio,'height_cm',' cm'),'Kilo':_value(bio,'weight_kg',' kg'),'VKİ':bmi,'Tercih edilen ayak':foot,'Mevkiler':p.positions.map(positionToText).join(' / ')}.entries)
            Chip(label:Text('${item.key}: ${item.value}')),
        ]),
        const SizedBox(height:12),
        ListTile(contentPadding:EdgeInsets.zero,title:const Text('Yetenek değerleri',style:TextStyle(fontWeight:FontWeight.w900)),trailing:canSkills?IconButton(tooltip:'Yetenekleri ve değeri düzenle',onPressed:()=>_edit(true),icon:const Icon(Icons.edit_outlined)):null),
        for(final e in skillLabels.entries) Padding(padding:const EdgeInsets.only(bottom:12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[Expanded(child:Text(e.value)),Text(skills[e.key]==null?'—':'${skills[e.key]} / 100',style:const TextStyle(fontWeight:FontWeight.w800))]),
          const SizedBox(height:5),LinearProgressIndicator(value:((skills[e.key] as num?)??0).toDouble()/100,minHeight:8,borderRadius:BorderRadius.circular(8)),
        ])),
        Text('Yetenekler ve piyasa değeri Admin tarafından manuel girilir. Değer kurgusaldır; kadro dengeleme reytingini değiştirmez.',style:Theme.of(context).textTheme.bodySmall),
      ],
    ]);
  }
}

class _ProfileEditor extends StatefulWidget {
  final PlayerProfileRepository repository;final int playerId;final bool ratings;final Map<String,dynamic> values;
  const _ProfileEditor({required this.repository,required this.playerId,required this.ratings,required this.values});
  @override State<_ProfileEditor> createState()=>_ProfileEditorState();
}
class _ProfileEditorState extends State<_ProfileEditor>{
  final form=GlobalKey<FormState>();late final Map<String,TextEditingController> fields;
  late String foot;bool saving=false;String? error;
  @override void initState(){super.initState();fields={for(final k in (widget.ratings?['market_value',...skillLabels.keys]:['birth_place','height_cm','weight_kg']))k:TextEditingController(text:widget.values[k]?.toString()??'')};foot=widget.values['preferred_foot']?.toString()??'';}
  @override void dispose(){for(final c in fields.values)c.dispose();super.dispose();}
  num? parse(String key){final text=fields[key]!.text.trim().replaceAll(',','.');return key=='weight_kg'?double.tryParse(text):int.tryParse(text);}
  Widget number(String k,String label,num min,num max)=>Padding(padding:const EdgeInsets.only(bottom:10),child:TextFormField(controller:fields[k],keyboardType:TextInputType.numberWithOptions(decimal:k=='weight_kg'),decoration:InputDecoration(labelText:label,helperText:'İsteğe bağlı · $min–$max'),validator:(v){if(v==null||v.trim().isEmpty)return null;final n=parse(k);return n==null||!n.isFinite||n<min||n>max?'Geçerli bir değer gir.':null;}));
  Future<void> save() async {
    if(saving||!form.currentState!.validate())return;
    setState((){saving=true;error=null;});
    try{
      if(widget.ratings){await widget.repository.saveSkills(widget.playerId,{for(final k in fields.keys)k:parse(k)});}
      else{await widget.repository.saveBiography(widget.playerId,{'birth_place':fields['birth_place']!.text.trim(),'height_cm':parse('height_cm'),'weight_kg':parse('weight_kg'),'preferred_foot':foot});}
      if(mounted)Navigator.pop(context,true);
    }catch(_){if(mounted)setState((){saving=false;error='Kaydedilemedi. Yetkini ve bağlantını kontrol et.';});}
  }
  @override Widget build(BuildContext context)=>AlertDialog(scrollable:true,title:Text(widget.ratings?'Yetenekler ve piyasa değeri':'Özgeçmişi düzenle'),content:Form(key:form,child:SizedBox(width:420,child:Column(mainAxisSize:MainAxisSize.min,children:[
    if(widget.ratings)...[number('market_value','Kurgusal piyasa değeri (₺)',0,1000000000),for(final e in skillLabels.entries)number(e.key,e.value,0,100)]else...[const Text('Bu bilgiler isteğe bağlıdır ve giriş yapmış kullanıcılara görünür.'),const SizedBox(height:8),TextFormField(controller:fields['birth_place'],maxLength:100,decoration:const InputDecoration(labelText:'Doğum yeri')),number('height_cm','Boy (cm)',80,250),number('weight_kg','Kilo (kg)',20,300),DropdownButtonFormField<String>(value:foot,decoration:const InputDecoration(labelText:'Tercih edilen ayak'),items:const [DropdownMenuItem(value:'',child:Text('Belirtilmedi')),DropdownMenuItem(value:'right',child:Text('Sağ')),DropdownMenuItem(value:'left',child:Text('Sol')),DropdownMenuItem(value:'both',child:Text('İki ayak'))],onChanged:(v)=>setState(()=>foot=v??''))],
    if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
  ]))),actions:[TextButton(onPressed:saving?null:()=>Navigator.pop(context,false),child:const Text('Vazgeç')),FilledButton(onPressed:saving?null:save,child:Text(saving?'Kaydediliyor…':'Kaydet'))]);
}
