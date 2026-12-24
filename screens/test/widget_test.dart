import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_black_box/main.dart';

void main() {
  late List<MethodCall> calls;
  late Map<String, dynamic> prefs;
  late List<Map> linked, history;
  late bool active;
  List<Map> zones = [];
  String? missing;
  bool denied = false;
  String? driveClass;
  void mock(int stage, String token) {
    calls = [];
    zones = [];
    missing = null;
    denied = false;
    prefs = {};
    linked = [];
    history = [];
    driveClass = null;
    active = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('blackbox'), (
          call,
        ) async {
          calls.add(call);
          switch (call.method) {
            case 'zones':
              return jsonEncode(zones);
            case 'zoneAdd':
              return call.arguments['id'] ?? 'new-zone';
            case 'currentLocation':
              return {'lat': 26.8, 'lon': 75.8};
            case 'connection':
              return token;
            case 'setupStage':
              return stage;
            case 'preferences':
              return prefs;
            case 'savePreferences':
              prefs.addAll(Map<String, dynamic>.from(call.arguments));
              return null;
            case 'startFall':
              history = [
                {
                  'kind': 'fall',
                  'id': 'fall-test',
                  'time': DateTime.now().millisecondsSinceEpoch,
                  'state': 'confirming',
                  'seconds': 20,
                  'linked': jsonEncode(linked),
                },
              ];
              return 'fall-test';
            case 'cancel':
              history.first['state'] = 'cancelled';
              return null;
            case 'incidentVote':
              history.first['vote'] = call.arguments['vote'];
              return null;
            case 'sendNow':
              history.first['state'] = 'synced';
              history.first['linked'] = jsonEncode([
                for (final p in linked) {...p, 'shared': true},
              ]);
              return null;
            case 'start':
              if (denied) {
                throw PlatformException(
                  code: 'permission',
                  message: 'Allow precise location',
                );
              }
              active = true;
              return null;
            case 'stop':
              active = false;
              return null;
            case 'tripHistory':
              return [
                {
                  'id': 7,
                  'started': 1700000000000,
                  'vehicle': 'Car',
                  'seconds': 123,
                  'finished': true,
                  'count': 1,
                  'distance': 1250.0,
                },
              ];
            case 'tripEvents':
              return [
                {'time': 1700000010000, 'kind': 'hard_braking'},
              ];
            case 'status':
              return {
                'active': active,
                'driveClass': driveClass,
                'recentEvents': driveClass == null
                    ? []
                    : [
                        {'kind': 'turn', 'time': 123456789},
                      ],
                'tripSeconds': 12,
                'sensors': missing == null ? 3 : 2,
                'missingSensors': missing,
                'status': 'Standby',
                'history': history,
              };
          }
          return null;
        });
  }

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Dashboard(
          token: 'test',
          fetch: (path, {token, body}) async =>
              path == '/v1/contacts' ? linked : [],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('Add, edit and remove a second zone without changing the first', (
    tester,
  ) async {
    mock(3, 'saved');
    zones.add({
      'id': 'home-zone',
      'name': 'My home',
      'lat': 25.0,
      'lon': 76.0,
      'radius': 300,
    });
    await show(tester);
    await tap(tester, 'Adult safety');
    await tap(tester, 'Add safe zone');
    await tap(tester, 'Use current location');
    await tester.enterText(find.byType(TextField), 'Office');
    await tap(tester, 'Save safe zone');
    expect(find.text('My home'), findsOneWidget);
    expect(
      calls.lastWhere((c) => c.method == 'zoneAdd').arguments['id'],
      isNull,
    );
    await tap(tester, 'Office');
    await tester.enterText(find.byType(TextField), 'Workplace');
    await tap(tester, 'Save safe zone');
    expect(
      calls.lastWhere((c) => c.method == 'zoneAdd').arguments['id'],
      'new-zone',
    );
    expect(find.text('Office'), findsNothing);
    await tap(tester, 'Workplace');
    await tap(tester, 'Remove safe zone');
    await tap(tester, 'Remove');
    expect(
      calls.lastWhere((c) => c.method == 'zoneRemove').arguments,
      'new-zone',
    );
    expect(find.text('Workplace'), findsNothing);
    expect(find.text('My home'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final sensor in ['GPS', 'Accelerometer', 'Gyroscope']) {
    testWidgets('Missing $sensor blocks starting a ride', (tester) async {
      mock(3, 'saved');
      linked = [
        {'device': '123', 'name': 'Alex'},
      ];
      missing = sensor;
      await show(tester);
      await tap(tester, 'Start drive');
      expect(find.text('Ride cannot start'), findsOneWidget);
      expect(calls.where((c) => c.method == 'start'), isEmpty);
      if (sensor == 'GPS') {
        await tap(tester, 'Open settings');
        expect(
          calls.where((call) => call.method == 'locationSettings'),
          hasLength(1),
        );
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Permission denial offers Android settings', (tester) async {
    mock(3, 'saved');
    linked = [
      {'device': '123', 'name': 'Alex'},
    ];
    denied = true;
    await show(tester);
    await tap(tester, 'Start drive');
    expect(active, isFalse);
    expect(find.text('Allow precise location'), findsOneWidget);
    await tap(tester, 'Open settings');
    expect(calls.where((call) => call.method == 'settings'), hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Trip details load the selected drive and handle missing speed', (
    tester,
  ) async {
    mock(3, 'saved');
    await show(tester);
    await tap(tester, 'Previous rides');
    final row = find.textContaining('1.25 km');
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(calls.singleWhere((c) => c.method == 'tripEvents').arguments, 7);
    expect(find.text('Hard braking'), findsOneWidget);
    expect(find.text('Speed unavailable'), findsOneWidget);
    expect(find.text('0:02:03'), findsOneWidget);
  });

  testWidgets(
    'Adult safety only starts sharing after selecting a linked account',
    (tester) async {
      mock(3, 'saved');
      linked = [
        {'name': 'Asha', 'device': 'linked-id'},
      ];
      await show(tester);
      await tap(tester, 'Adult safety');
      final sharing = calls.where((call) => call.method == 'liveShare');
      expect(sharing, isEmpty);
      final control = find.byType(Switch).last;
      await tester.ensureVisible(control);
      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(sharing.single.arguments['device'], 'linked-id');
    },
  );

  testWidgets('Tabs keep one navigation bar and accept rapid changes', (
    tester,
  ) async {
    mock(3, 'saved');
    await show(tester);
    final drive = tester.element(find.text('Drive'));
    await tester.tap(find.text('Adult safety'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Set safe zone'), findsOneWidget);
    expect(find.text('Start drive'), findsOneWidget);
    expect(find.text('Start drive').hitTestable(), findsNothing);
    expect(tester.element(find.text('Drive')), same(drive));
    await tester.tap(find.text('Circle'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tap(tester, 'Drive');
    expect(find.text('Start drive'), findsOneWidget);
    expect(find.text('Add contact'), findsNothing);
    expect(find.text('Set safe zone'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Back from contact form restores the circle without restarting a transition on refresh',
    (tester) async {
      mock(3, 'saved');
      await show(tester);
      await tap(tester, 'Circle');
      await tap(tester, 'Add contact');
      await tester.enterText(find.byType(TextField).first, 'Alex');
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Alex'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('Save contact'), findsOneWidget);
      expect(find.text('Add contact'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Save contact'), findsNothing);
      expect(find.text('Add contact'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('An urgent check interrupts an in-flight tab change', (
    tester,
  ) async {
    mock(3, 'saved');
    await show(tester);
    await tester.tap(find.text('Circle'));
    await tester.pump();
    history = [
      {
        'id': 'immediate',
        'kind': 'fall',
        'state': 'confirming',
        'time': DateTime.now().millisecondsSinceEpoch,
        'seconds': 20,
      },
    ];
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(find.text('I’m okay · Cancel alert').hitTestable(), findsOneWidget);
    expect(find.text('Start drive'), findsNothing);
    expect(find.text('Add contact'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'New crash interrupts voting and skipped feedback stays optional',
    (tester) async {
      mock(3, 'saved');
      Map check(String id, String kind) => {
        'id': id,
        'kind': kind,
        'state': 'confirming',
        'time': DateTime.now().millisecondsSinceEpoch,
        'seconds': 20,
      };
      history = [check('one', 'crash')];
      await show(tester);
      await tap(tester, 'I’m okay · Cancel alert');
      expect(find.text('What actually happened?'), findsOneWidget);
      history = [check('two', 'crash'), ...history];
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('What actually happened?'), findsNothing);
      await tap(tester, 'I’m okay · Cancel alert');
      await tap(tester, 'Skip');
      history = [check('three', 'demo'), ...history];
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tap(tester, 'I’m okay · Cancel alert');
      expect(find.text('What actually happened?'), findsNothing);
      expect(calls.where((c) => c.method == 'incidentVote'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduced motion switches tabs immediately', (tester) async {
    mock(3, 'saved');
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await show(tester);
    await tester.tap(find.text('Circle'));
    await tester.pump();
    expect(find.text('Start drive'), findsNothing);
    expect(find.text('Add contact'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Guide leads to sign-in and registration', (tester) async {
    mock(0, '');
    await tester.pumpWidget(const BlackBox());
    await tester.pumpAndSettle();
    expect(find.text('How trip protection works'), findsOneWidget);
    await tap(tester, 'Continue');
    expect(find.text('Sign in'), findsOneWidget);
    await tap(tester, 'New here? Create an account');
    expect(find.text('Create account'), findsOneWidget);
  });
  testWidgets(
    'Signed-in users can skip contact setup and explore the dashboard',
    (tester) async {
      mock(2, 'saved');
      await tester.pumpWidget(const BlackBox());
      await tester.pumpAndSettle();
      await tap(tester, 'Start drive');
      expect(find.text('Add a contact first'), findsOneWidget);
      await tap(tester, 'Maybe later');
      await tap(tester, 'Adult safety');
      expect(find.text('Set safe zone'), findsOneWidget);
      await tap(tester, 'Settings');
      expect(find.text('Practice a fall check'), findsOneWidget);
      expect(calls.where((c) => c.method == 'start'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Only a saved, valid contact enables driving and removing it restores the gate',
    (tester) async {
      mock(3, 'saved');
      await show(tester);
      await tap(tester, 'Start drive');
      await tap(tester, 'Add contact');
      await tap(tester, 'Save contact');
      expect(find.textContaining('Enter a name'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Alex');
      await tester.enterText(find.byType(TextField).last, '+1 415 555 0134');
      await tap(tester, 'Save contact');
      expect(jsonDecode(prefs['phones']).first['name'], 'Alex');
      await tap(tester, 'Start drive');
      expect(find.text('Drive in progress'), findsOneWidget);
      await tap(tester, 'End drive');
      await tap(tester, 'Circle');
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tap(tester, 'Remove contact');
      await tap(tester, 'Remove');
      await tap(tester, 'Drive');
      await tap(tester, 'Start drive');
      expect(find.text('Add a contact first'), findsOneWidget);
      expect(calls.where((c) => c.method == 'start').length, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Drive shows the nine labels without starting a check from a display update',
    (tester) async {
      mock(3, 'saved');
      active = true;
      await show(tester);
      expect(find.text('Waiting for motion data'), findsOneWidget);
      for (final entry in const {
        'normal_driving': 'Normal driving',
        'turn': 'Turn',
        'sharp_turn': 'Sharp turn',
        'braking': 'Braking',
        'hard_braking': 'Hard braking',
        'bump': 'Bump',
        'pothole': 'Pothole',
        'near_miss': 'Near miss',
        'crash': 'Possible crash',
      }.entries) {
        driveClass = entry.key;
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        final live = find.byKey(const ValueKey('liveDriveLabel')).hitTestable();
        expect(tester.widget<Text>(live).data, entry.value);
        expect(find.text('I’m okay · Cancel alert'), findsNothing);
      }
      expect(find.text('Turn'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('An accepted app contact is rechecked before starting', (
    tester,
  ) async {
    mock(3, 'saved');
    linked = [
      {'device': '123', 'name': 'Alex'},
    ];
    await show(tester);
    await tap(tester, 'Start drive');
    expect(active, isTrue);
    await tap(tester, 'End drive');
    linked = [];
    await tap(tester, 'Start drive');
    expect(active, isFalse);
    expect(find.text('Add a contact first'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Countdown preferences persist for future checks', (
    tester,
  ) async {
    mock(3, 'saved');
    await show(tester);
    await tap(tester, 'Alert countdown');
    await tap(tester, '30 s');
    await tap(tester, 'Save countdown');
    expect(prefs['seconds'], 30);
    expect(find.text('30 seconds to cancel'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Fall checks need a contact, practice stays available', (
    tester,
  ) async {
    mock(3, 'saved');
    await show(tester);
    await tap(tester, 'Adult safety');
    await tap(tester, 'Fall check');
    expect(find.text('Add contact'), findsOneWidget);
    expect(find.text('Start 20s fall check'), findsNothing);
    await tap(tester, 'Practice without sending');
    expect(calls.lastWhere((c) => c.method == 'preview').arguments, 'fall');
    expect(calls.where((c) => c.method == 'startFall'), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Manual fall alert can be cancelled or sent to the linked inbox',
    (tester) async {
      mock(3, 'saved');
      linked = [
        {'device': 'local', 'name': 'Asha'},
      ];
      await show(tester);
      await tap(tester, 'Adult safety');
      await tap(tester, 'Fall check');
      await tap(tester, 'Start 20s fall check');
      expect(find.text('Did you fall?'), findsOneWidget);
      expect(find.textContaining('Asha will get a fall alert'), findsOneWidget);
      await tap(tester, 'I’m okay · Cancel alert');
      expect(find.text('What actually happened?'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNWidgets(9));
      await tap(tester, 'Bump');
      await tap(tester, 'Submit vote');
      expect(calls.singleWhere((c) => c.method == 'incidentVote').arguments, {
        'id': 'fall-test',
        'vote': 'bump',
      });
      expect(find.text('Fall check'), findsOneWidget);
      expect(calls.where((c) => c.method == 'sendNow'), isEmpty);
      await tap(tester, 'Fall check');
      await tap(tester, 'Start 20s fall check');
      await tap(tester, 'Send help alert now');
      expect(find.text('Fall alert sent.'), findsOneWidget);
      expect(find.text('IN INBOX'), findsOneWidget);
      expect(find.text('Export local sensor CSV'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
