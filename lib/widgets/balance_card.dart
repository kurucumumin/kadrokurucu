import 'package:flutter/material.dart';

import '../models/formation.dart';
import '../services/team_generator.dart';

class BalanceCard extends StatelessWidget {
  final TeamResult result;

  const BalanceCard({super.key, required this.result});

  String _label(double value) {
    if (value >= 96) return 'Mükemmel denge';
    if (value >= 90) return 'Çok dengeli';
    if (value >= 82) return 'Dengeli';
    if (value >= 70) return 'Orta seviye';
    return 'Denge geliştirilebilir';
  }

  @override
  Widget build(BuildContext context) {
    final value = result.balancePercent;
    final scheme = Theme.of(context).colorScheme;
    final activeRoles = TacticalRole.values
        .where((role) => result.formation.countForRole(role) > 0)
        .toList();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.primaryContainer.withOpacity(.72),
            scheme.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.primary.withOpacity(.12)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 600;
          final summary = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Takım Dengesi', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${value.round()}%', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, color: scheme.primary)),
                  const SizedBox(width: 10),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(_label(value), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: value / 100, minHeight: 9),
              ),
              const SizedBox(height: 8),
              Text(
                'Toplam rating farkı: ${result.ratingDifference.toStringAsFixed(1)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          );

          final details = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: activeRoles.map((role) {
              final percent = result.roleBalancePercent(role);
              return Container(
                width: narrow ? (constraints.maxWidth - 8) / 2 : 128,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  color: scheme.surface.withOpacity(.82),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.outlineVariant.withOpacity(.65)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tacticalRoleToText(role), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text('${percent.round()}%', style: TextStyle(fontWeight: FontWeight.w900, color: scheme.primary)),
                  ],
                ),
              );
            }).toList(),
          );

          if (narrow) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [summary, const SizedBox(height: 14), details]);
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [Expanded(child: summary), const SizedBox(width: 22), Expanded(child: details)],
          );
        },
      ),
    );
  }
}
