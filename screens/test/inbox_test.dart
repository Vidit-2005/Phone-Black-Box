import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_black_box/alerts.dart';

void main() {
  testWidgets('Inbox filters, refresh, message details and care connections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now().millisecondsSinceEpoch;
    var filter = InboxFilter.all;
    Map? viewed, person;
    var refreshed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: StatefulBuilder(
          builder: (context, update) => InboxPage(
            history: [
              {'kind': 'zone_entry', 'state': 'local', 'time': now - 60000},
              {
                'kind': 'demo',
                'state': 'demo_complete',
                'time': now - 86400000,
              },
            ],
            inbox: [
              {
                'kind': 'crash',
                'owner': 'abc',
                'time': now,
                'lat': 23,
                'lon': 72,
              },
              {'kind': 'zone_exit', 'owner': 'abc', 'time': now - 120000},
            ],
            care: [
              {'name': 'Aarav', 'device': 'abc'},
            ],
            filter: filter,
            select: (v) => update(() => filter = v),
            view: (e) => viewed = e,
            showCare: (p) => person = p,
            message: '',
            refresh: () async {
              refreshed = true;
            },
            invite: () {},
            close: () {},
          ),
        ),
      ),
    );
    expect(find.text('Inbox'), findsOneWidget);
    await tester.tap(find.text('Received'));
    await tester.pumpAndSettle();
    expect(find.text('Personal reminder'), findsNothing);
    await tester.tap(find.text('Crash alert'));
    expect(viewed?['owner'], 'abc');
    await tester.tap(find.text('My activity'));
    await tester.pumpAndSettle();
    expect(find.text('Crash alert'), findsNothing);
    expect(find.text('Personal reminder'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh inbox'));
    expect(refreshed, isTrue);
    await tester.tap(find.byTooltip('Care Circle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aarav'));
    await tester.pumpAndSettle();
    expect(person?['device'], 'abc');
  });
}
