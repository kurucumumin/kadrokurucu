import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/screens/access_gate.dart';
import 'package:kadro_kurucu_app/screens/community_lobby.dart';
import 'package:kadro_kurucu_app/services/storage_service.dart';
import 'package:kadro_kurucu_app/services/supabase_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

const profile = {
  'first_name': 'Ada',
  'last_name': 'Kaya',
  'sport': 'football',
  'position_code': 'striker'
};

class FakePortal implements SupabaseRepository {
  final calls = <String>[];
  bool pending = false;
  bool approved = false;
  bool admin = false;
  @override
  Future<RowData> portal(String op, [RowData args = const {}]) async {
    calls.add(op);
    if (op == 'request') pending = true;
    if (op == 'cancel') pending = false;
    if (op == 'join') approved = true;
    return {
      'profile': profile,
      'groups': <RowData>[
        {
          'id': 'a',
          'name': 'Saha A',
          'role': admin
              ? 'admin'
              : approved
                  ? 'player'
                  : null,
          'listed': true,
          'pending': pending
        },
      ],
      'requests': [
        if (admin && !calls.contains('approve') && !calls.contains('reject'))
          {
            'group_id': 'a',
            'user_id': 'user2',
            'name': 'Deniz Can',
            'sport': 'basketball',
            'position': 'Pivot'
          },
      ],
      if (op == 'join') 'selected': 'a',
    };
  }

  @override
  Future<void> signOut() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Admin sees a request and approves it from a narrow screen',
      (tester) async {
    final api = FakePortal()..admin = true;
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
        MaterialApp(home: CommunityLobby(repository: api, onSelected: (_) {})));
    await tester.pumpAndSettle();
    expect(find.text('Deniz Can'), findsOneWidget);
    expect(find.text('Basketbol · Pivot'), findsOneWidget);
    await tester.ensureVisible(find.text('Onayla'));
    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();
    expect(find.text('Deniz Can'), findsNothing);
    expect(api.calls, ['home', 'approve']);
    expect(tester.takeException(), isNull);
  });
  test('Separate caches for each account and community', () async {
    SharedPreferences.setMockInitialValues(
        {'kadrokurucu_last_selected_player_v1': 5});
    final prefs = await SharedPreferences.getInstance();
    final a = StorageService(prefs, scope: 'one:a');
    final b = StorageService(prefs, scope: 'one:b');
    final other = StorageService(prefs, scope: 'two:a');
    expect(a.loadLastSelectedPlayerId(), isNull);
    await a.saveLastSelectedPlayerId(8);
    await a.saveUgcTermsAccepted(true);
    expect(a.loadLastSelectedPlayerId(), 8);
    for (final peer in [b, other]) {
      expect(peer.loadLastSelectedPlayerId(), isNull);
      expect(peer.loadUgcTermsAccepted(), isFalse);
    }
    expect(StorageService(prefs).loadLastSelectedPlayerId(), 5);
  });
  testWidgets('Guest preview is static and fits a small phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: PublicPreview(demo: true, onLogin: () {}, onToggle: () {})));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 maç  ·  14 gol'), findsOneWidget);
    expect(find.text('Martılar'), findsNWidgets(2));
    expect(find.text('Topluluklarım'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Profile requires both names, sport and matching position',
      (tester) async {
    RowData? saved;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: MembershipProfileForm(
                    busy: false, onSave: (v) => saved = v)))));
    await tester.tap(find.text('Kaydet ve devam et'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.text('Bu alan zorunlu'), findsNWidgets(2));
    await tester.enterText(find.byType(TextFormField).first, ' Ada ');
    await tester.enterText(find.byType(TextFormField).last, 'Kaya');
    Future<void> pick(String field, String value) async {
      await tester.tap(find.text(field).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(value).last);
      await tester.pumpAndSettle();
    }

    await pick('Branş', 'Futbol');
    await pick('Mevki', 'Forvet');
    await tester.tap(find.text('Kaydet ve devam et'));
    await tester.pumpAndSettle();
    expect(saved, profile);
    await pick('Futbol', 'Voleybol');
    expect(find.text('Forvet'), findsNothing);
  });
  testWidgets('A request waits for approval and an invitation opens the group',
      (tester) async {
    final api = FakePortal();
    CommunityChoice? choice;
    await tester.binding.setSurfaceSize(const Size(360, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: CommunityLobby(repository: api, onSelected: (g) => choice = g)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Katılım isteği gönder'));
    await tester.tap(find.text('Katılım isteği gönder'));
    await tester.pumpAndSettle();
    expect(choice, isNull);
    expect(find.textContaining('Yönetici onayı bekleniyor'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'abc');
    await tester.tap(find.text('Kodla katıl'));
    await tester.pumpAndSettle();
    expect(choice?.id, 'a');
    expect(api.calls, ['home', 'request', 'join']);
    expect(tester.takeException(), isNull);
  });
}
