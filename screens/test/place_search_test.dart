import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_black_box/zones.dart';
import 'package:phone_black_box/ui.dart' show bridge;

void main() {
  testWidgets('Choose a named place and refine its pin before saving', (
    tester,
  ) async {
    Map? saved;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      if (call.method == 'searchPlaces') {
        return [
          {'label': 'City Park, Jaipur', 'lat': 26.8, 'lon': 75.8},
        ];
      }
      if (call.method == 'zoneAdd') saved = call.arguments as Map;
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: ZoneEditor(
          zone: null,
          close: () {},
          saved: (_) {},
          canShare: false,
        ),
      ),
    );
    await tester.tap(find.text('Search by place name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'City Park');
    await tester.pump();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('City Park, Jaipur'));
    await tester.pumpAndSettle();
    final map = find.byType(AreaMap);
    expect(tester.widget<AreaMap>(map).center.latitude, 26.8);
    await tester.tapAt(tester.getCenter(map) + const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save safe zone'));
    await tester.pumpAndSettle();
    expect(saved?['name'], 'City Park');
    expect(saved!['lon'], greaterThan(75.8));
  });
}
