import 'package:flutter/material.dart';
import '../services/team_fund_repository.dart';

class TeamFundPage extends StatefulWidget {
  const TeamFundPage({super.key, required this.repository, required this.canManage});
  final TeamFundRepository repository;
  final bool canManage;
  @override
  State<TeamFundPage> createState() => _TeamFundPageState();
}

class _TeamFundPageState extends State<TeamFundPage> {
  String _currency = 'TRY';
  Map<String, dynamic>? _pool;
  List<Map<String, dynamic>> _items = [], _entries = [];
  bool _busy = false, _loading = true;
  String? _error;
  int _generation = 0;

  int _amount(Map<String, dynamic> row, String key) => (row[key] as num?)?.toInt() ?? 0;
  String _money(int amount) => fundMoney(amount, _currency);
  int get _collected => _amount(_pool ?? {}, 'collected_cents');
  int get _spent => _amount(_pool ?? {}, 'spent_cents');
  int get _balance => _collected - _spent;
  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final generation = ++_generation;
    final currency = _currency;
    setState(() { _loading = true; _error = null; });
    try {
      final pool = await widget.repository.pool(currency);
      final items = await widget.repository.items(currency);
      final entries = widget.canManage ? await widget.repository.entries(currency) : <Map<String, dynamic>>[];
      if (!mounted || generation != _generation) return;
      setState(() { _pool = pool; _items = items; _entries = entries; });
    } catch (_) {
      if (mounted && generation == _generation) setState(() => _error = 'Havuz bilgileri alınamadı. Bağlantıyı ve v3.0.2 SQL kurulumunu kontrol et.');
    } finally {
      if (mounted && generation == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _write(Future<void> Function() action) async {
    if (_busy || _loading || !widget.canManage) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kayıt işlendi.')));
    } catch (e) {
      if (!mounted) return;
      final error = e.toString().contains('FUND_INSUFFICIENT') ? 'Havuz bakiyesi yetersiz.' : 'İşlem doğrulanamadı. Tekrar kaydetmeden önce işlem geçmişini yenile.';
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _form({required String kind, Map<String, dynamic>? item}) async {
    if (_busy || _loading || !widget.canManage) return;
    final isItem = kind == 'item', isPurchase = kind == 'purchase';
    final currency = _currency;
    final result = await showDialog<_FundFormResult>(context: context, builder: (_) => _FundEntryDialog(
      kind: kind, currency: currency, itemName: item?['name']?.toString(),
      initialAmount: isPurchase ? _amount(item!, 'target_cents') : null,
      balance: _balance,
    ));
    if (result == null || !mounted || currency != _currency) return;
    if (isItem) {
      await _write(() => widget.repository.addItem(currency, result.name, result.amount));
    } else if (isPurchase) {
      await _write(() => widget.repository.purchase(currency, item!['id'] as String, result.amount, result.note));
    } else {
      await _write(() => widget.repository.contribute(currency, result.name, result.amount, result.note));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final disabled = _loading || _busy || _error != null;
    final pending = _items.where((i) => i['purchased_at'] == null).toList();
    final purchased = _items.where((i) => i['purchased_at'] != null).toList();
    final remainingTargets = pending.fold<int>(0, (sum, i) => sum + _amount(i, 'target_cents'));
    return Scaffold(
      appBar: AppBar(title: const Text('Ortak havuz'), actions: [IconButton(onPressed: _busy || _loading ? null : _load, tooltip: 'Yenile', icon: const Icon(Icons.refresh))]),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [Expanded(child: Text('Takım kasası', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900))),
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'TRY', label: Text('₺ TL')), ButtonSegment(value: 'EUR', label: Text('€ EUR'))], selected: {_currency}, onSelectionChanged: _busy || _loading ? null : (v) { setState(() { _currency = v.first; _pool = null; _items = []; _entries = []; }); _load(); })]),
        const SizedBox(height: 8),
        const Text('Tüm branşlar için ortak ekipman bütçesi. Yalnızca teslim alınan paralar ve gerçekleşen harcamalar kaydedilir; uygulama ödeme almaz.'),
        const SizedBox(height: 12),
        if (_loading || _busy) const LinearProgressIndicator(),
        if (_error != null) Card(child: ListTile(leading: const Icon(Icons.error_outline), title: Text(_error!), trailing: IconButton(onPressed: _loading || _busy ? null : _load, icon: const Icon(Icons.refresh)))),
        if (_pool != null && !_loading && _error == null) ...[
          Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(24)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Kullanılabilir bakiye', style: TextStyle(color: scheme.onPrimaryContainer)),
            const SizedBox(height: 6), Text(_money(_balance), style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w900)),
            const SizedBox(height: 16), Row(children: [Expanded(child: _metric('Toplanan', _money(_collected), Icons.savings_outlined)), Expanded(child: _metric('Harcanan', _money(_spent), Icons.shopping_bag_outlined))]),
          ])),
          if (widget.canManage) ...[
            const SizedBox(height: 12), Wrap(spacing: 8, runSpacing: 8, children: [FilledButton.icon(onPressed: disabled ? null : () => _form(kind: 'contribution'), icon: const Icon(Icons.add_card), label: const Text('Para girişi kaydet')), OutlinedButton.icon(onPressed: disabled ? null : () => _form(kind: 'item'), icon: const Icon(Icons.add_shopping_cart), label: const Text('Ürün hedefi ekle'))]),
          ],
          const SizedBox(height: 22), Text('Alınacak ürünler · ${pending.length}', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8), Text('Toplam hedef: ${_money(remainingTargets)} · Eksik: ${_money(remainingTargets > _balance ? remainingTargets - _balance : 0)}'),
          const Text('Bakiye ortaktır; ürün hedeflerine ayrı ayrı para rezerve edilmez.'),
          if (pending.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Henüz ürün hedefi yok.')),
          for (final item in pending) _itemCard(item, disabled),
          const SizedBox(height: 22), Text('Satın alınan ürünler · ${purchased.length}', style: Theme.of(context).textTheme.titleLarge),
          if (purchased.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Henüz satın alma kaydı yok.')),
          for (final item in purchased) _itemCard(item, disabled),
          if (widget.canManage) ...[
            const SizedBox(height: 22), Text('İşlem geçmişi · Son 100 kayıt', style: Theme.of(context).textTheme.titleLarge),
            if (_entries.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Henüz işlem yok.')),
            for (final entry in _entries) _entryCard(entry),
          ] else const Padding(padding: EdgeInsets.only(top: 20), child: Text('Kişisel ödeme kayıtlarını yalnızca yöneticiler görebilir.')),
        ],
      ]))),
    );
  }

  Widget _metric(String title, String value, IconData icon) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon), const SizedBox(height: 4), Text(title), Text(value, style: const TextStyle(fontWeight: FontWeight.bold))]);

  Widget _itemCard(Map<String, dynamic> item, bool disabled) {
    final bought = item['purchased_at'] != null;
    final target = _amount(item, 'target_cents');
    final progress = target <= 0 ? 0.0 : (_balance / target).clamp(0.0, 1.0).toDouble();
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Icon(bought ? Icons.check_circle_outline : Icons.shopping_bag_outlined), const SizedBox(width: 10), Expanded(child: Text(item['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w800))), Text(bought ? 'Alındı' : 'Planlandı')]),
      const SizedBox(height: 8), Text(bought ? 'Ödenen: ${_money(_amount(item, 'purchased_cents'))}' : 'Hedef fiyat: ${_money(target)}'),
      if (!bought) ...[
        const SizedBox(height: 8), LinearProgressIndicator(value: progress), const SizedBox(height: 4), Text('Ortak bakiye hedefin %${(progress * 100).round()} kadarını karşılıyor.'),
        if (widget.canManage) Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: disabled ? null : () => _form(kind: 'purchase', item: item), icon: const Icon(Icons.check), label: const Text('Satın alındı olarak kaydet'))),
      ],
    ])));
  }

  Widget _entryCard(Map<String, dynamic> entry) {
    final contribution = entry['kind'] == 'contribution';
    String itemName = 'Ürün';
    for (final item in _items) { if (item['id'] == entry['item_id']) itemName = item['name'].toString(); }
    final date = DateTime.tryParse(entry['created_at'].toString())?.toLocal();
    final dateText = date == null ? '' : '${date.day}.${date.month}.${date.year}';
    final note = entry['note']?.toString() ?? '';
    return Card(child: ListTile(leading: Icon(contribution ? Icons.south_west : Icons.north_east), title: Text(contribution ? entry['payer'].toString() : itemName), subtitle: Text('${contribution ? 'Para girişi' : 'Satın alma'} · $dateText${note.isEmpty ? '' : '\n$note'}'), trailing: Text('${contribution ? '+' : '−'}${_money(_amount(entry, 'amount_cents'))}', style: const TextStyle(fontWeight: FontWeight.bold))));
  }
}

class _FundFormResult {
  const _FundFormResult(this.name, this.amount, this.note);
  final String name, note;
  final int amount;
}

class _FundEntryDialog extends StatefulWidget {
  const _FundEntryDialog({required this.kind, required this.currency, this.itemName, this.initialAmount, required this.balance});
  final String kind, currency;
  final String? itemName;
  final int? initialAmount;
  final int balance;
  @override State<_FundEntryDialog> createState() => _FundEntryDialogState();
}

class _FundEntryDialogState extends State<_FundEntryDialog> {
  final _name = TextEditingController(), _amount = TextEditingController(), _note = TextEditingController();
  final _key = GlobalKey<FormState>();
  bool get _purchase => widget.kind == 'purchase';
  bool get _item => widget.kind == 'item';
  @override void initState() { super.initState(); final amount = widget.initialAmount; if (amount != null) _amount.text = '${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}'; }
  @override void dispose() { _name.dispose(); _amount.dispose(); _note.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => AlertDialog(
    title: Text(_purchase ? 'Satın alma kaydı' : _item ? 'Ürün hedefi ekle' : 'Para girişi kaydet'),
    content: SingleChildScrollView(child: Form(key: _key, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_purchase) Text('${widget.itemName} · Kullanılabilir bakiye: ${fundMoney(widget.balance, widget.currency)}'),
      if (!_purchase) TextFormField(controller: _name, maxLength: 100, decoration: InputDecoration(labelText: _item ? 'Ürün adı' : 'Ödemeyi yapan kişi'), validator: (v) => v == null || v.trim().isEmpty ? 'Bu alan zorunlu.' : null),
      TextFormField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: '${_item ? 'Hedef fiyat' : _purchase ? 'Gerçekleşen fiyat' : 'Alınan tutar'} (${widget.currency})'), validator: (v) { final value = parseFundAmount(v ?? ''); if (value == null) return 'Geçerli pozitif tutar gir.'; if (_purchase && value > widget.balance) return 'Bakiye yetersiz.'; return null; }),
      if (!_item) TextFormField(controller: _note, maxLength: 250, decoration: const InputDecoration(labelText: 'Açıklama (isteğe bağlı)')),
      if (!_item) const Text('Yalnızca gerçekleşmiş işlemi kaydet. Bu işlem para transferi yapmaz.'),
    ]))),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')), FilledButton(onPressed: () { if (_key.currentState!.validate()) Navigator.pop(context, _FundFormResult(_name.text.trim(), parseFundAmount(_amount.text)!, _note.text.trim())); }, child: const Text('Kaydet'))],
  );
}
