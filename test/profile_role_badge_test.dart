import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/models/user_role.dart';
import 'package:kadro_kurucu_app/widgets/profile_role_badge.dart';
void main() {
  testWidgets('admin and organizer have distinct role badges', (tester) async {
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:ProfileRoleBadge(role:UserRole.admin))));
    expect(find.byIcon(Icons.admin_panel_settings), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:ProfileRoleBadge(role:UserRole.organizer))));
    expect(find.byIcon(Icons.admin_panel_settings), findsNothing);
    expect(find.text('Organizatör'), findsOneWidget);
  });
}
