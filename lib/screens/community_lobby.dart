import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/sport_type.dart';
import '../widgets/account_settings_sheet.dart';
import '../services/supabase_repository.dart';

typedef RowData = Map<String, dynamic>;

class CommunityChoice {
  const CommunityChoice(this.id, this.name);
  final String id, name;
}

class CommunityLobby extends StatefulWidget {
  const CommunityLobby(
      {super.key, required this.repository, required this.onSelected});
  final SupabaseRepository repository;
  final ValueChanged<CommunityChoice> onSelected;
  @override
  State<CommunityLobby> createState() => _CommunityLobbyState();
}

class _CommunityLobbyState extends State<CommunityLobby> {
  RowData? _data;
  String? _error;
  bool _busy = false, _editing = false;
  final _code = TextEditingController();
  String _search = '';
  List<RowData> _rows(String key) =>
      ((_data?[key] as List?) ?? []).cast<RowData>();

  @override
  void initState() {
    super.initState();
    _run('home');
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(String op, [RowData args = const {}]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.portal(op, args);
      if (!mounted) return;
      if (op == 'invite') {
        final code = result['code'] as String;
        await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('Topluluk daveti'),
                    content: SelectableText(
                        '$code\n\nTek kullanımlık · 7 gün geçerli. Bu kodla katılan kişi yönetici onayı beklemez.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Kapat')),
                      FilledButton(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: code));
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: const Text('Kopyala'))
                    ]));
        return;
      }
      setState(() {
        _data = result;
        _editing = false;
      });
      if (op == 'join') _code.clear();
      final selected = result['selected'];
      if (selected != null) {
        final row = _rows('groups').firstWhere((r) => r['id'] == selected);
        _open(row);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = switch (op) {
              'join' =>
                'Davet kullanılamadı. Kodu, geçerlilik süresini ve üyeliğini kontrol et.',
              'approve' ||
              'reject' =>
                'İstek değişmiş olabilir. Listeyi yenile.',
              'profile' =>
                'Profil kaydedilemedi. Bilgilerini ve bağlantını kontrol et.',
              _ => 'İşlem tamamlanamadı. Bağlantını kontrol edip tekrar dene.',
            });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open(RowData group) {
    if (group['role'] != null) {
      widget.onSelected(CommunityChoice(group['id'], group['name']));
    }
  }

  Future<void> _deleteAccount() async {
    if (!await confirmAccountDeletion(context) || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.deleteCurrentAccount();
      await widget.repository.signOut();
    } catch (_) {
      if (mounted) setState(() => _error = 'Hesap silme işlemi tamamlanamadı.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    var name = '';
    var listed = false;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, change) => AlertDialog(
                    title: const Text('Topluluk oluştur'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          autofocus: true,
                          maxLength: 80,
                          onChanged: (v) => change(() => name = v.trim()),
                          decoration:
                              const InputDecoration(labelText: 'Topluluk adı')),
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: listed,
                          onChanged: (v) => change(() => listed = v),
                          title: const Text('Keşifte göster'),
                          subtitle: Text(listed
                              ? 'Üyeler başvuru yapabilir. Onayı sen verirsin.'
                              : 'Sadece davet koduyla katılım.')),
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Vazgeç')),
                      FilledButton(
                          onPressed: name.isEmpty
                              ? null
                              : () => Navigator.pop(ctx, true),
                          child: const Text('Oluştur'))
                    ])));
    if (ok == true && mounted) {
      await _run('create', {'name': name, 'listed': listed});
    }
  }

  Widget _heading(String label) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8),
      child: Text(label,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold)));

  Widget _member(RowData g) {
    final group = {'group_id': g['id']};
    final requests =
        _rows('requests').where((r) => r['group_id'] == g['id']).toList();
    final admin = g['role'] == 'admin';
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading:
                          Icon(g['listed'] ? Icons.groups : Icons.lock_outline),
                      title: Text(g['name']),
                      subtitle: Text(admin
                          ? 'Yönetici'
                          : g['role'] == 'organizer'
                              ? 'Organizatör'
                              : 'Üye'),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: _busy ? null : () => _open(g)),
                  if (admin) ...[
                    Wrap(spacing: 8, children: [
                      OutlinedButton.icon(
                          onPressed: _busy ? null : () => _run('invite', group),
                          icon: const Icon(Icons.link),
                          label: const Text('Davet kodu oluştur')),
                      TextButton(
                          onPressed: _busy
                              ? null
                              : () => _run(
                                  'listed', {...group, 'listed': !g['listed']}),
                          child: Text(g['listed']
                              ? 'Keşiften kaldır'
                              : 'Keşifte göster')),
                    ]),
                    if (requests.isNotEmpty)
                      _heading('Katılım istekleri (${requests.length})'),
                    for (final r in requests) ...[
                      const Divider(),
                      Text(r['name'],
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(
                          '${SportType.parse(r['sport']).label} · ${r['position']}'),
                      Wrap(spacing: 8, children: [
                        FilledButton.tonal(
                            onPressed: _busy
                                ? null
                                : () => _run('approve',
                                    {...group, 'user_id': r['user_id']}),
                            child: const Text('Onayla')),
                        TextButton(
                            onPressed: _busy
                                ? null
                                : () => _run('reject',
                                    {...group, 'user_id': r['user_id']}),
                            child: const Text('Reddet')),
                      ]),
                    ],
                  ],
                ])));
  }

  @override
  Widget build(BuildContext context) {
    final profile = _data?['profile'] as RowData?;
    final groups = _rows('groups');
    final mine = groups.where((g) => g['role'] != null);
    final others = groups.where((g) =>
        g['role'] == null &&
        (g['name'] as String).toLowerCase().contains(_search.toLowerCase()));
    return Scaffold(
        appBar: AppBar(
            title:
                Text(profile == null || _editing ? 'Profilim' : 'Topluluklar'),
            actions: [
              if (profile != null && !_editing)
                IconButton(
                    tooltip: 'Profili düzenle',
                    onPressed:
                        _busy ? null : () => setState(() => _editing = true),
                    icon: const Icon(Icons.person_outline)),
              if (!_editing)
                IconButton(
                    tooltip: 'Yenile',
                    onPressed: _busy ? null : () => _run('home'),
                    icon: const Icon(Icons.refresh)),
              PopupMenuButton<String>(
                enabled: !_busy,
                onSelected: (_) => _deleteAccount(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Hesabı sil'))
                ],
              ),
              IconButton(
                  tooltip: 'Çıkış yap',
                  onPressed: _busy ? null : widget.repository.signOut,
                  icon: const Icon(Icons.logout)),
            ]),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 660),
                    child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
                        children: [
                          if (_busy) const LinearProgressIndicator(),
                          if (_error != null)
                            Card(
                                child: ListTile(
                                    title: Text(_error!),
                                    trailing: IconButton(
                                        onPressed: () => _run('home'),
                                        icon: const Icon(Icons.refresh)))),
                          if (_data != null && (profile == null || _editing))
                            MembershipProfileForm(
                              profile: profile,
                              busy: _busy,
                              onSave: (values) => _run('profile', values),
                              onCancel: profile == null
                                  ? null
                                  : () => setState(() => _editing = false),
                            )
                          else if (profile != null) ...[
                            Text('Merhaba, ${profile['first_name']}',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w900)),
                            const SizedBox(height: 6),
                            const Text(
                                'Topluluğunu seç veya yeni bir gruba katıl.'),
                            _heading('Topluluklarım'),
                            if (mine.isEmpty)
                              const Text('Henüz bir topluluğa üye değilsin.'),
                            for (final g in mine) _member(g),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                                onPressed: _busy ? null : _create,
                                icon: const Icon(Icons.add),
                                label: const Text('Topluluk oluştur')),
                            _heading('Davet kodun var mı?'),
                            TextField(
                                controller: _code,
                                autocorrect: false,
                                enableSuggestions: false,
                                decoration: const InputDecoration(
                                    labelText: 'Topluluk davet kodu',
                                    helperText:
                                        'Oyuncu kodu, topluluğa girdikten sonra Hesap bölümünde kullanılır.',
                                    helperMaxLines: 3)),
                            const SizedBox(height: 10),
                            FilledButton(
                                onPressed: _busy
                                    ? null
                                    : () => _run(
                                        'join', {'code': _code.text.trim()}),
                                child: const Text('Kodla katıl')),
                            _heading('Toplulukları keşfet'),
                            TextField(
                                decoration: const InputDecoration(
                                    prefixIcon: Icon(Icons.search),
                                    hintText: 'Topluluk ara'),
                                onChanged: (s) =>
                                    setState(() => _search = s.trim())),
                            const SizedBox(height: 10),
                            if (others.isEmpty)
                              const Text('Listelenecek topluluk bulunamadı.'),
                            for (final g in others)
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(g['name'],
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium),
                                            Text(g['pending']
                                                ? 'Yönetici onayı bekleniyor. Onay sonrası listeyi yenile.'
                                                : 'Katılım için yönetici onayı gerekir.'),
                                            TextButton(
                                                onPressed: _busy
                                                    ? null
                                                    : () => _run(
                                                        g['pending']
                                                            ? 'cancel'
                                                            : 'request',
                                                        {'group_id': g['id']}),
                                                child: Text(g['pending']
                                                    ? 'İsteği geri çek'
                                                    : 'Katılım isteği gönder')),
                                          ]))),
                          ],
                        ])))));
  }
}

const positionsBySport = {
  SportType.football: {
    'goalkeeper': 'Kaleci',
    'leftBack': 'Sol bek',
    'centerBack': 'Stoper',
    'rightBack': 'Sağ bek',
    'leftWing': 'Sol açık',
    'midfield': 'Orta saha',
    'rightWing': 'Sağ açık',
    'striker': 'Forvet'
  },
  SportType.basketball: {
    'pg': 'Oyun kurucu',
    'sg': 'Şutör gard',
    'sf': 'Kısa forvet',
    'pf': 'Uzun forvet',
    'c': 'Pivot'
  },
  SportType.volleyball: {
    'setter': 'Pasör',
    'opposite': 'Pasör çaprazı',
    'outside': 'Smaçör',
    'middle': 'Orta oyuncu',
    'libero': 'Libero'
  },
};

class MembershipProfileForm extends StatefulWidget {
  const MembershipProfileForm(
      {super.key,
      this.profile,
      required this.busy,
      required this.onSave,
      this.onCancel});
  final RowData? profile;
  final bool busy;
  final ValueChanged<RowData> onSave;
  final VoidCallback? onCancel;
  @override
  State<MembershipProfileForm> createState() => _MembershipProfileFormState();
}

class _MembershipProfileFormState extends State<MembershipProfileForm> {
  final _form = GlobalKey<FormState>();
  late String first = widget.profile?['first_name'] ?? '',
      last = widget.profile?['last_name'] ?? '';
  late SportType? sport =
      widget.profile == null ? null : SportType.parse(widget.profile!['sport']);
  late String? position = widget.profile?['position_code'];
  Widget _field(String label, String value, ValueChanged<String> change) =>
      TextFormField(
          textCapitalization: TextCapitalization.words,
          initialValue: value,
          maxLength: 40,
          validator: (s) =>
              s == null || s.trim().isEmpty ? 'Bu alan zorunlu' : null,
          onChanged: change,
          decoration: InputDecoration(labelText: label));
  @override
  Widget build(BuildContext context) => Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.profile == null ? 'Profilini tamamla' : 'Profilini düzenle',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text(
            'Başvurduğun topluluğun yöneticisi bu bilgileri görür. Oyuncu geçmişin yalnızca oyuncu koduyla bağlanır.'),
        const SizedBox(height: 20),
        _field('Ad', first, (s) => first = s),
        _field('Soyad', last, (s) => last = s),
        DropdownButtonFormField<SportType>(
            initialValue: sport,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Branş'),
            items: [
              for (final s in SportType.values)
                DropdownMenuItem(value: s, child: Text(s.label))
            ],
            validator: (v) => v == null ? 'Branş seç' : null,
            onChanged: (s) => setState(() {
                  if (sport != s) position = null;
                  sport = s;
                })),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
            key: ValueKey(sport),
            initialValue: position,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Mevki'),
            items: [
              if (sport != null)
                for (final e in positionsBySport[sport]!.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value))
            ],
            validator: (v) => v == null ? 'Mevki seç' : null,
            onChanged: sport == null ? null : (s) => position = s),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: widget.busy
                ? null
                : () {
                    if (_form.currentState!.validate()) {
                      widget.onSave({
                        'first_name': first.trim(),
                        'last_name': last.trim(),
                        'sport': sport!.name,
                        'position_code': position
                      });
                    }
                  },
            child: const Text('Kaydet ve devam et')),
        if (widget.onCancel != null)
          TextButton(
              onPressed: widget.busy ? null : widget.onCancel,
              child: const Text('Vazgeç')),
      ]));
}
