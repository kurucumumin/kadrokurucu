import 'package:flutter/material.dart';
import '../models/sport_type.dart';
import '../services/sport_catalog_repository.dart';
import '../widgets/sport_catalog_panel.dart';
import '../widgets/court_game_panel.dart';
import '../widgets/court_season_panel.dart';
import '../services/court_game_repository.dart';

class SportSelector extends StatelessWidget {
  const SportSelector({super.key, required this.selected, required this.onChanged});
  final SportType selected;
  final ValueChanged<SportType> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    child: Row(children: [
      for (final sport in SportType.values) ...[
        if (sport != SportType.football) const SizedBox(width: 6),
        Expanded(child: Semantics(button: true, selected: sport == selected, child: Material(
          color: Colors.transparent,
          child: InkWell(key: ValueKey('sport-${sport.name}'), borderRadius: BorderRadius.circular(14), onTap: () => onChanged(sport), child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            height: 54,
            decoration: BoxDecoration(
              gradient: sport == selected ? LinearGradient(colors: [sport.start, sport.end]) : null,
              color: sport == selected ? null : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(sport.symbol, style: const TextStyle(fontSize: 17)),
              Text(sport.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: sport == selected ? Colors.white : Theme.of(context).colorScheme.onSurface)),
            ]),
          )),
        ))),
      ],
    ]),
  );
}

class SportLandingPage extends StatelessWidget {
  const SportLandingPage({super.key, required this.sport, required this.onFootball, this.repository, this.playerId, this.userId, this.canManage = false});
  final SportType sport;
  final VoidCallback onFootball;
  final SportCatalogRepository? repository;
  final int? playerId;
  final String? userId;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final basketball = sport == SportType.basketball;
    final features = basketball ? ['Dengeli 3v3 ve 5v5 kadrolar', 'Periyot ve 1/2/3 sayı takibi', 'Sayı, asist ve ribaund istatistikleri'] : ['Dengeli voleybol kadroları', 'Set ve sayı takibi', 'Ace, smaç ve blok istatistikleri'];
    return SingleChildScrollView(
      key: ValueKey('landing-${sport.name}'),
      padding: const EdgeInsets.all(16),
      child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [sport.start, sport.end]), borderRadius: BorderRadius.circular(26)),
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _CourtPainter(basketball))),
            Padding(padding: const EdgeInsets.all(24), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(sport.symbol, style: const TextStyle(fontSize: 42)),
              const SizedBox(height: 16),
              const Text('MULTISPORT · MAÇ MERKEZİ', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
              const SizedBox(height: 8),
              Text(sport.label, style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900)),
              Text(sport.subtitle, style: const TextStyle(color: Colors.white, fontSize: 16)),
              const SizedBox(height: 18),
              Text(sport.formats, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ])),
          ]),
        ),
        const SizedBox(height: 24),
        if (repository != null) CourtGamePanel(key: ValueKey('court-${sport.name}-$userId-$canManage'), sport: sport, repository: CourtGameRepository(repository!.client), canManage: canManage, signedIn: userId != null),
        const SizedBox(height: 16),
        if (repository != null && userId != null) CourtSeasonPanel(key: ValueKey('season-${sport.name}-$userId'),sport:sport,repository:CourtGameRepository(repository!.client)),
        if (repository != null) ...[
          SportCatalogPanel(key: ValueKey('${sport.name}-$userId-$playerId'), sport: sport, repository: repository!, playerId: playerId),
          const SizedBox(height: 24),
        ] else const Text('Spor kataloğu için bulut bağlantısı gerekli.'),
        Text('Spor özellikleri', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final feature in features) Card(child: ListTile(leading: Icon(Icons.schedule, color: scheme.primary), title: Text(feature), subtitle: Text(repository == null ? 'Bulut bağlantısı gerekli' : 'Maç merkezi'))),
        const SizedBox(height: 16),
        Text('Maç kayıtları futbol verilerinden bağımsız saklanır.', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: onFootball, child: const Text('Futbola dön')),
      ]))),
    );
  }
}

class _CourtPainter extends CustomPainter {
  const _CourtPainter(this.basketball);
  final bool basketball;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.white.withValues(alpha: .13)..style = PaintingStyle.stroke..strokeWidth = 2;
    final r = Rect.fromLTWH(size.width * .47, 16, size.width * .68, size.height - 32);
    canvas.drawRect(r, p);
    canvas.drawLine(Offset(r.center.dx, r.top), Offset(r.center.dx, r.bottom), p);
    if (basketball) {
      canvas.drawCircle(r.center, r.height * .18, p);
      canvas.drawRect(Rect.fromLTWH(r.left, r.center.dy - r.height * .18, r.width * .22, r.height * .36), p);
      canvas.drawArc(Rect.fromCenter(center: Offset(r.left, r.center.dy), width: r.width * .65, height: r.height * .82), -1.5708, 3.14159, false, p);
    } else {
      for (final x in [r.left + r.width / 3, r.right - r.width / 3]) {
        canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), p);
      }
    }
  }
  @override
  bool shouldRepaint(covariant _CourtPainter oldDelegate) => basketball != oldDelegate.basketball;
}
