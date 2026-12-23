import 'package:flutter/material.dart';

import '../models/match_record.dart';
import '../services/app_controller.dart';

/// Read-only, on-demand report. No vote data is written to local storage.
class FootballMvpAdminDialog extends StatefulWidget {
  const FootballMvpAdminDialog({super.key, required this.controller, required this.match});

  final AppController controller;
  final MatchRecord match;

  @override
  State<FootballMvpAdminDialog> createState() => _FootballMvpAdminDialogState();
}

class _FootballMvpAdminDialogState extends State<FootballMvpAdminDialog> {
  late Future<List<Map<String, dynamic>>> _report;
  late final String? _userId;

  @override
  void initState() {
    super.initState();
    _userId = widget.controller.appUser?.userId;
    _report = _load();
  }

  bool get _allowed => widget.controller.isAdmin &&
      _userId != null && widget.controller.appUser?.userId == _userId &&
      widget.controller.remoteRepository?.currentUserId == _userId;

  Future<List<Map<String, dynamic>>> _load() async {
    if (!_allowed) throw StateError('Admin yetkisi gerekli.');
    return widget.controller.remoteRepository!.fetchAdminMvpReport(widget.match.id);
  }

  void _refresh() => setState(() => _report = _load());

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) => AlertDialog(
      title: Row(children: [
        const Icon(Icons.admin_panel_settings_outlined),
        const SizedBox(width: 8),
        const Expanded(child: Text('MVP oy dağılımı')),
        if (_allowed) IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: 'Oyları yenile'),
      ]),
      content: SizedBox(
        width: 480,
        child: !_allowed
            ? const Text('Bu rapor yalnızca Admin hesabına açıktır.')
            : FutureBuilder<List<Map<String, dynamic>>>(
                future: _report,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
                  }
                  if (snapshot.hasError) {
                    return const Text('Oylar alınamadı. Admin yetkisini, SQL güncellemesini ve bağlantıyı kontrol edip yenile.');
                  }
                  return _results(context, snapshot.data ?? const []);
                },
              ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat'))],
    ),
  );

  Widget _results(BuildContext context, List<Map<String, dynamic>> votes) {
    final names = <int, String>{for (final p in widget.match.allPlayers) p.id: p.name};
    final grouped = <int, List<Map<String, dynamic>>>{for (final id in names.keys) id: []};
    for (final vote in votes) {
      final id = (vote['player_id'] as num).toInt();
      grouped.putIfAbsent(id, () => []).add(vote);
    }
    final ids = grouped.keys.toList()..sort((a, b) {
      final count = grouped[b]!.length.compareTo(grouped[a]!.length);
      return count != 0 ? count : (names[a] ?? '$a').compareTo(names[b] ?? '$b');
    });
    final theme = Theme.of(context);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.match.title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('${votes.length} toplam oy · Yalnızca Admin', style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          const Text('Oylama açıkken görülen dağılım geçicidir; kazanan mevcut MVP kurallarına göre belirlenir.'),
          if (votes.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Henüz oy kaydı yok.')),
          const SizedBox(height: 8),
          for (final id in ids) ...[
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(names[id] ?? 'Eski oyuncu (#$id)', style: const TextStyle(fontWeight: FontWeight.w700))),
                    Text('${grouped[id]!.length} oy', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: votes.isEmpty ? 0.0 : grouped[id]!.length / votes.length),
                  if (grouped[id]!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    for (final vote in grouped[id]!)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text('• ${vote['voter_name'] ?? 'Bilinmeyen hesap'}${vote['is_own'] == true ? ' (Sen)' : ''}'),
                      ),
                  ],
                ]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
