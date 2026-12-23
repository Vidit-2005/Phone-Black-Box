import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:phone_black_box/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('All nine master windows agree with desktop ONNX predictions', (
    tester,
  ) async {
    await tester.pumpWidget(const BlackBox());
    const expected = {
      "braking": "braking",
      "hard_braking": "near_miss",
      "sharp_turn": "sharp_turn",
      "crash": "crash",
      "turn": "turn",
      "near_miss": "hard_braking",
      "normal_driving": "normal_driving",
      "bump": "pothole",
      "pothole": "pothole",
    };
    for (final sample in expected.entries) {
      final result = await const MethodChannel('blackbox')
          .invokeMapMethod<String, dynamic>('replay', sample.key);
      expect(result?['prediction'], sample.value, reason: sample.key);
    }
  });

  testWidgets(
    'Practice confirmation can cancel or expire without entering the upload queue',
    (tester) async {
      const bridge = MethodChannel('blackbox');
      Future<Map> latest() async {
        final state = await bridge.invokeMapMethod<String, dynamic>('status');
        return (state!['history'] as List).firstWhere(
          (e) => e['kind'] == 'demo',
        );
      }

      await bridge.invokeMethod('preview');
      final first = await latest();
      expect(first['state'], 'confirming');
      await bridge.invokeMethod('cancel', first['id']);
      expect((await latest())['state'], 'cancelled');
      await bridge.invokeMethod('preview');
      final seconds = (await latest())['seconds'] as int;
      await Future<void>.delayed(Duration(seconds: seconds + 1));
      expect((await latest())['state'], 'demo_complete');
    },
  );
}
