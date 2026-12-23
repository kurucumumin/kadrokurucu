import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/models/sport_type.dart';
import 'package:kadro_kurucu_app/screens/sport_landing_page.dart';

void main() {
  test('Unknown or absent preference defaults to football', () {
    expect(SportType.parse(null), SportType.football);
    expect(SportType.parse('unknown'), SportType.football);
    for (final sport in SportType.values) {
      expect(SportType.parse(sport.name), sport);
    }
    expect(SportType.values.where((s) => s.available), [SportType.football]);
  });
  testWidgets('Sport selection and preview fit a narrow dark screen', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = SportType.football;
    await tester.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: Scaffold(body: StatefulBuilder(builder: (context, setState) => Column(children: [
      SportSelector(selected: selected, onChanged: (sport) => setState(() => selected = sport)),
      Expanded(child: selected.available ? const Text('Futbol ekranı') : SportLandingPage(sport: selected, onFootball: () => setState(() => selected = SportType.football))),
    ])))));
    await tester.tap(find.byKey(const ValueKey('sport-basketball')));
    await tester.pumpAndSettle();
    expect(find.text('Dengeli 3v3 ve 5v5 kadrolar'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sport-volleyball')));
    await tester.pumpAndSettle();
    expect(find.text('Set ve sayı takibi'), findsOneWidget);
    await tester.ensureVisible(find.text('Futbola dön'));
    await tester.tap(find.text('Futbola dön'));
    await tester.pumpAndSettle();
    expect(find.text('Futbol ekranı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
