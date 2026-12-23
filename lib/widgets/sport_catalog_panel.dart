import 'package:flutter/material.dart';
import '../models/sport_type.dart';
import '../services/sport_catalog_repository.dart';

class SportCatalogPanel extends StatefulWidget {
  const SportCatalogPanel({super.key, required this.sport, required this.repository, required this.playerId});
  final SportType sport;
  final SportCatalogRepository repository;
  final int? playerId;
  @override
  State<SportCatalogPanel> createState() => _SportCatalogPanelState();
}

class _SportCatalogPanelState extends State<SportCatalogPanel> {
  late Future<SportCatalog> _future;
  String? _chosen;
  bool _saving = false;
  String? _message;
  @override
  void initState() { super.initState(); _future = widget.repository.load(widget.sport, widget.playerId); }
  void _reload() => setState(() { _chosen = null; _message = null; _future = widget.repository.load(widget.sport, widget.playerId); });
  Future<void> _save(SportCatalog catalog, String code) async {
    if (_saving || widget.playerId == null) return;
    setState(() { _saving = true; _message = null; });
    try {
      await widget.repository.savePosition(widget.sport, widget.playerId!, code, exists: catalog.position != null);
      if (!mounted) return;
      setState(() { _chosen = null; _message = 'Pozisyonun kaydedildi.'; _future = widget.repository.load(widget.sport, widget.playerId); });
    } catch (_) {
      if (mounted) setState(() { _message = 'Kaydedilemedi. Yenileyip tekrar dene.'; });
    } finally { if (mounted) setState(() => _saving = false); }
  }
  Future<void> _jersey(SportCatalog catalog) async {
    var text=catalog.jerseyNumber?.toString()??'';
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Forma numaram'),content:TextFormField(initialValue:text,keyboardType:TextInputType.number,maxLength:2,onChanged:(v)=>text=v,decoration:const InputDecoration(helperText:'0–99 veya boş bırak')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Vazgeç')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Kaydet'))]));
    if(ok!=true||!mounted)return;
    final n=int.tryParse(text.trim());
    if(text.trim().isNotEmpty&&(n==null||n<0||n>99)){setState(()=>_message='0–99 arasında bir numara gir.');return;}
    setState(()=>_saving=true);
    try{await widget.repository.saveJersey(widget.sport,widget.playerId!,n);if(mounted)_reload();}catch(_){if(mounted)setState(()=>_message='Forma numarası kaydedilemedi.');}finally{if(mounted)setState(()=>_saving=false);}
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return FutureBuilder<SportCatalog>(future: _future, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
      if (snapshot.hasError || !snapshot.hasData) return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Spor bilgileri yüklenemedi. SQL güncellemesini veya bağlantını kontrol et.'), TextButton(onPressed: _reload, child: const Text('Tekrar dene'))])));
      final catalog = snapshot.data!;
      final selected = _chosen ?? catalog.position;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Spor formatları', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final n in catalog.formats) Chip(label: Text('${n}v$n'), backgroundColor: scheme.secondaryContainer, labelStyle: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w700))]),
        const SizedBox(height: 16),
        Text('Pozisyonlar', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final p in catalog.positions) Chip(label: Text(p.label))]),
        const SizedBox(height: 16),
        Card(clipBehavior: Clip.antiAlias, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(gradient: LinearGradient(colors: [widget.sport.start, widget.sport.end])), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${widget.sport.symbol}  Spor profilim', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)), const SizedBox(height: 4), const Text('Her spor için ayrı pozisyon ve puan', style: TextStyle(color: Colors.white))])),
          Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.playerId == null) const Text('Spor profilini oluşturmak için hesabını oyuncu profiline davet koduyla bağla. İzleyici olarak spor bilgilerini inceleyebilirsin.') else ...[
              DropdownButtonFormField<String>(key: ValueKey(catalog.position), value: catalog.positions.any((p) => p.code == selected) ? selected : null, isExpanded: true, decoration: const InputDecoration(labelText: 'Pozisyonum', border: OutlineInputBorder()), items: [for (final p in catalog.positions) DropdownMenuItem(value: p.code, child: Text(p.label, overflow: TextOverflow.ellipsis))], onChanged: _saving ? null : (v) => setState(() { _chosen = v; _message = null; })),
              const SizedBox(height: 12),
              Text(catalog.rating == null ? 'Puan: Henüz değerlendirilmedi' : 'Puan: ${catalog.rating!.toStringAsFixed(1)} / 5', style: theme.textTheme.bodyMedium),
              const SizedBox(height: 12),
              FilledButton(onPressed: selected == null || selected == catalog.position || _saving ? null : () => _save(catalog, selected), child: Text(_saving ? 'Kaydediliyor…' : 'Pozisyonu kaydet')),
              if(catalog.position!=null) OutlinedButton(onPressed:_saving?null:()=>_jersey(catalog),child:Text('Forma numaram: ${catalog.jerseyNumber?.toString()??'Belirtilmedi'}')),
              if (_message != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_message!)),
            ],
          ])),
        ])),
      ]);
    });
  }
}
