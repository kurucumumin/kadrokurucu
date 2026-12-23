import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kadro_kurucu_app/models/match_record.dart';
import 'package:kadro_kurucu_app/screens/dashboard_page.dart';
import 'package:kadro_kurucu_app/services/app_controller.dart';
import 'package:kadro_kurucu_app/services/storage_service.dart';

MatchRecord sample({DateTime? deadline, bool finalized = false, bool completed = true}) => MatchRecord(
  id: 'test-match', playedAt: DateTime.now().add(const Duration(days: 1)),
  title: 'Test maçı', teamSizeLabel: '8v8', formationId: 'f', formationName: 'Test',
  teamASlots: const {}, teamBSlots: const {}, scoreA: 0, scoreB: 0,
  goalsByPlayerId: const {}, balancePercent: 100, teamAColorValue: 0xff0000ff,
  teamBColorValue: 0xffff0000, isCompleted: completed,
  mvpVotingEndsAt: deadline, mvpFinalized: finalized,
);

void main() {
  test('MVP deadline distinguishes pending and finalized results', () {
    final past = DateTime.now().subtract(const Duration(minutes: 1));
    final pending = sample(deadline: past);
    expect(pending.mvpVotingOpen, false);
    expect(pending.mvpResultPending, true);
    expect(sample(deadline: past, finalized: true).mvpResultPending, false);
    expect(sample().mvpResultPending, false);
    expect(sample(deadline: DateTime.now().add(const Duration(hours: 1))).mvpVotingOpen, true);
    expect(MatchRecord.fromJson(pending.toJson()).mvpResultPending, true);
    expect(sample(deadline: past, finalized: true).copyWith(title: 'Yeni').mvpFinalized, true);
  });

  testWidgets('Dashboard empty state and upcoming match fit narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final c = AppController(StorageService(await SharedPreferences.getInstance()));
    c.initialCloudSyncComplete = true;
    String? opened;
    Widget app() => MaterialApp(home: Scaffold(body: DashboardPage(controller: c,
      onOpenMatch: (id) => opened = id, onNavigate: (_) {}, onAccount: () {})));
    await tester.pumpWidget(app());
    expect(find.text('Yaklaşan maç yok'), findsOneWidget);
    c.matches = [sample(completed: false)];
    await tester.pumpWidget(app());
    expect(find.text('Test maçı'), findsOneWidget);
    await tester.ensureVisible(find.text('Maç detayları'));
    await tester.tap(find.text('Maç detayları'));
    expect(opened, 'test-match');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
