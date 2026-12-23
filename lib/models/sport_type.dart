import 'package:flutter/material.dart';

enum SportType {
  football('Futbol', '⚽', 'Sahaya çık, takımını kur.', Color(0xff103d2b), Color(0xff398a53), '5v5 · 6v6 · 7v7 · 8v8'),
  basketball('Basketbol', '🏀', 'Parkede kendi oyununu oyna.', Color(0xff71351f), Color(0xffb45f24), '3v3 · 5v5'),
  volleyball('Voleybol', '🏐', 'Takım ruhunu fileye taşı.', Color(0xff173b67), Color(0xff367bb7), '2v2 · 4v4 · 6v6');

  const SportType(this.label, this.symbol, this.subtitle, this.start, this.end, this.formats);
  final String label, symbol, subtitle, formats;
  final Color start, end;
  bool get available => this == football;
  static SportType parse(String? value) => values.firstWhere((s) => s.name == value, orElse: () => football);
}
