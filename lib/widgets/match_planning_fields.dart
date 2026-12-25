import 'package:flutter/material.dart';
import '../models/match_atmosphere.dart';

class MatchVenueField extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const MatchVenueField({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final options = [...matchVenues, if (value.isNotEmpty && !matchVenues.contains(value)) value];
    return DropdownButtonFormField<String>(
      key: ValueKey(value), value: value.isEmpty ? defaultMatchVenue : value, isExpanded: true,
      decoration: const InputDecoration(labelText: 'Saha seç', prefixIcon: Icon(Icons.stadium_outlined)),
      items: options.map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(),
      onChanged: (v) { if (v != null) onChanged(v); },
    );
  }
}

class MatchAtmosphereFields extends StatelessWidget {
  final String condition;
  final int? temperature;
  final ValueChanged<String> onCondition;
  final ValueChanged<int?> onTemperature;
  const MatchAtmosphereFields({super.key, required this.condition, required this.temperature, required this.onCondition, required this.onTemperature});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('Atmosfer', style: TextStyle(fontWeight: FontWeight.w800)),
    const SizedBox(height: 6),
    const Text('İsteğe bağlı · Manuel hava ve sıcaklık bilgisi'),
    const SizedBox(height: 8),
    Wrap(spacing: 10, runSpacing: 10, children: [
      SizedBox(width: 235, child: DropdownButtonFormField<String>(
        key: ValueKey(condition), value: weatherLabels.containsKey(condition) ? condition : '', isExpanded: true,
        decoration: const InputDecoration(labelText: 'Hava durumu', prefixIcon: Icon(Icons.cloud_outlined)),
        items: weatherLabels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
        onChanged: (v) => onCondition(v ?? ''),
      )),
      SizedBox(width: 190, child: DropdownButtonFormField<int>(
        key: ValueKey(temperature), value: temperature ?? -999, isExpanded: true,
        decoration: const InputDecoration(labelText: 'Sıcaklık', prefixIcon: Icon(Icons.thermostat_outlined)),
        items: [const DropdownMenuItem(value: -999, child: Text('Belirtilmedi')), for (int i=0; i<=60; i++) DropdownMenuItem(value:i, child: Text('$i °C')), for (int i=-1; i>=-50; i--) DropdownMenuItem(value:i, child: Text('$i °C'))],
        onChanged: (v) => onTemperature(v == -999 ? null : v),
      )),
    ]),
  ]);
}
