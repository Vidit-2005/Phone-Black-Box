import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_black_box/zones.dart';

void main() {
  Map sample(double lat) => {
    'lat': lat,
    'lon': 75.0,
    'accuracy': 5,
    'time': DateTime.now().millisecondsSinceEpoch,
  };
  testWidgets(
    'Resume immediately replaces a stalled request and ignores late replies',
    (tester) async {
      final pending = Completer<Map>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveLocation(
              fetch: () async {
                if (++calls == 1) return pending.future;
                return {'fix': sample(21)};
              },
            ),
          ),
        ),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(calls, 2);
      pending.complete({'fix': sample(19)});
      await tester.pump();
      expect(
        tester.widget<MovingMap>(find.byType(MovingMap)).position.latitude,
        21,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Poll after two seconds, recover from a timeout and clear on stop',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveLocation(
              fetch: () async {
                calls++;
                if (calls == 2) return Completer<Map>().future;
                return {
                  'fix': calls == 1
                      ? sample(20)
                      : calls == 3
                      ? sample(21)
                      : null,
                };
              },
            ),
          ),
        ),
      );
      await tester.pump();
      Future<void> advance(int seconds) async {
        await tester.pump(Duration(seconds: seconds));
        await tester.pump();
      }

      await advance(2);
      expect(calls, 2);
      await advance(6);
      expect(find.byType(MovingMap), findsOneWidget);
      if (calls == 2) await advance(2);
      expect(
        tester.widget<MovingMap>(find.byType(MovingMap)).position.latitude,
        21,
      );
      await advance(2);
      expect(find.byType(MovingMap), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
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
