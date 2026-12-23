import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_black_box/zones.dart';

void main() {
  testWidgets('Live pin follows fresh fixes and disappears on stop or expiry', (
    tester,
  ) async {
    Map? fix = {
      'lat': 20.5,
      'lon': 75.0,
      'accuracy': 5,
      'time': DateTime.now().millisecondsSinceEpoch,
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LiveLocation(fetch: () async => {'fix': fix})),
      ),
    );
    await tester.pump();
    final map = find.byType(AreaMap);
    expect(tester.widget<AreaMap>(map).marker!.latitude, 20.5);
    fix = {
      ...fix,
      'lat': 20.502,
      'zone': {'name': 'Home', 'lat': 20.5, 'lon': 75.0, 'radius': 100},
    };
    Future<void> poll() async {
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
    }

    await poll();
    await tester.pump(const Duration(milliseconds: 425));
    expect(
      tester.widget<AreaMap>(map).marker!.latitude,
      inExclusiveRange(20.5, 20.502),
    );
    await tester.pump(const Duration(milliseconds: 500));
    final area = tester.widget<AreaMap>(map);
    expect(area.marker!.latitude, 20.502);
    expect(area.center.latitude, 20.5);
    expect(area.controller!.camera.center.latitude, closeTo(20.502, 0.00001));
    expect(find.textContaining('OUTSIDE'), findsOneWidget);
    fix = null;
    await poll();
    expect(map, findsNothing);
    fix = {'lat': 19.5, 'lon': 72.0, 'accuracy': 5, 'time': 1};
    await poll();
    expect(map, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
