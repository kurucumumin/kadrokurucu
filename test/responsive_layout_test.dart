import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/ui/responsive.dart';

void main() {
  testWidgets('ResponsivePage renders on 320px phone without exception', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ResponsivePage(
            child: Column(
              children: [
                Text('KadroKurucu'),
                TextField(),
                FilledButton(onPressed: null, child: Text('Kaydet')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('KadroKurucu'), findsOneWidget);
  });

  testWidgets('ResponsivePage keeps desktop content centered', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ResponsivePage(
            maxWidth: 1120,
            child: SizedBox(height: 100, child: Text('desktop')),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final box = tester.getSize(find.byType(ConstrainedBox).last);
    expect(box.width, lessThanOrEqualTo(1120));
  });
}
