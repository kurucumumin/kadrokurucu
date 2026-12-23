import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kadro_kurucu_app/models/match_record.dart';
import 'package:kadro_kurucu_app/screens/match_history_page.dart';
import 'package:kadro_kurucu_app/services/app_controller.dart';
import 'package:kadro_kurucu_app/services/storage_service.dart';

MatchRecord sample(int n, {String? id, DateTime? createdAt, bool legacy = false}) => MatchRecord(
  id: id ?? 'match-$n',
  playedAt: DateTime.utc(2026, 12, 20 - n),
  createdAt: legacy ? null : (createdAt ?? DateTime.utc(2026, 12, n)),
  title: 'Maç $n',
  teamSizeLabel: '8v8', formationId: 'f', formationName: 'Test',
  teamASlots: const {}, teamBSlots: const {}, scoreA: 0, scoreB: 0,
  goalsByPlayerId: const {}, balancePercent: 100,
  teamAColorValue: 0xff0000ff, teamBColorValue: 0xffff0000,
  isCompleted: n.isEven,
);

void main() {
  test('creation time takes precedence over scheduled date and survives copies/cache', () {
    final matches = [sample(1), sample(3), sample(2)]
      ..sort(MatchRecord.newestCreatedFirst);
    expect(matches.map((m) => m.id), ['match-3', 'match-2', 'match-1']);
    final m = matches.first;
    expect(MatchRecord.fromJson(m.toJson()).createdAt, m.createdAt);
    expect(m.copyWith(playedAt: DateTime.utc(2027)).createdAt, m.createdAt);
    final time = DateTime.utc(2026, 12, 15);
    expect(sample(1, id: '${time.microsecondsSinceEpoch}', legacy: true).listCreatedAt, time);
    final legacy = sample(1, legacy: true);
    expect(legacy.listCreatedAt, legacy.playedAt);
  });

  testWidgets('latest five, show all, collapse, filter and reopen', (tester) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final controller = AppController(StorageService(await SharedPreferences.getInstance()));
    controller.matches = List.generate(8, (i) => sample(i + 1));
    Widget app({bool active = true}) => MaterialApp(home: Scaffold(
      body: MatchHistoryPage(controller: controller, isActive: active),
    ));
    await tester.pumpWidget(app());
    expect(find.text('5 / 8 maç gösteriliyor'), findsOneWidget);
    expect(find.text('Maç 8'), findsOneWidget);
    expect(find.text('Maç 4'), findsOneWidget);
    expect(find.text('Maç 3'), findsNothing);
    expect(tester.getTopLeft(find.text('Maç 8')).dy, lessThan(tester.getTopLeft(find.text('Maç 4')).dy));
    final toggle = find.byKey(const ValueKey('toggle-all-matches'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('8 / 8 maç gösteriliyor'), findsOneWidget);
    expect(find.text('Maç 1'), findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Maç 1'), findsNothing);
    await tester.ensureVisible(find.text('Tamamlanan'));
    await tester.tap(find.text('Tamamlanan'));
    await tester.pumpAndSettle();
    expect(find.text('4 / 4 maç gösteriliyor'), findsOneWidget);
    expect(find.text('Maç 7'), findsNothing);
    await tester.pumpWidget(app(active: false));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('5 / 8 maç gösteriliyor'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
