import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:phone_black_box/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const server = String.fromEnvironment('API_BASE');
  testWidgets(
    'Dashboard opens before pairing and driving requires acceptance',
    (tester) async {
      // Use the isolated integration backend and leave the installation's real credentials intact.
      var stage = 0, token = '';
      var starts = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('blackbox'),
        (call) async {
          switch (call.method) {
            case 'connection':
              return token;
            case 'setupStage':
              return stage;
            case 'saveSetupStage':
              stage = call.arguments;
              return null;
            case 'pair':
              token = call.arguments['token'];
              return null;
            case 'start':
              starts++;
              return null;
            case 'status':
              return {'active': false, 'status': 'Standby', 'history': []};
          }
          return null;
        },
      );
      final id = DateTime.now().microsecondsSinceEpoch;
      const password = 'test-setup-passphrase';
      final http = HttpClient();
      Future<Map> post(String path, Map body, [String? auth]) async {
        final req = await http.postUrl(Uri.parse(server).resolve(path));
        req.headers.contentType = ContentType.json;
        if (auth != null) req.headers.set('authorization', 'Bearer $auth');
        req.write(jsonEncode(body));
        final res = await req.close();
        expect(res.statusCode, inInclusiveRange(200, 201));
        return jsonDecode(await utf8.decodeStream(res));
      }

      Future<void> waitFor(Finder f) async {
        for (int i = 0; i < 50 && f.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(f, findsOneWidget);
      }

      Future<void> tap(String text) async {
        final f = find.text(text);
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      final companion = await post('/auth/register', {
        'email': 'companion-$id@example.test',
        'password': password,
      });
      await tester.pumpWidget(const BlackBox());
      await tester.pumpAndSettle();
      await tap('Continue');
      await tap('New here? Create an account');
      await tester.enterText(find.byType(TextField).first, 'Test driver');
      await tester.enterText(
        find.byType(TextField).at(1),
        'driver-$id@example.test',
      );
      await tester.enterText(find.byType(TextField).last, password);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tap('Create account');
      await waitFor(find.text('Start drive'));
      await tap('Start drive');
      await tap('Maybe later');
      expect(starts, 0);
      await tap('Circle');
      await tap('Invite or link an account');
      await waitFor(find.text('Create invitation'));
      await tap('Create invitation');
      await waitFor(find.byType(SelectableText));
      final code = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      expect(starts, 0);
      await post('/v1/contacts/accept', {'code': code}, companion['token']);
      await tap('Check for acceptance');
      await waitFor(find.text('1 linked contact(s) in your circle.'));
      await tap('CLOSE');
      await tap('Drive');
      await tap('Start drive');
      await tester.pump(const Duration(seconds: 1));
      expect(starts, 1);
      expect(stage, 3);
      http.close();
    },
    skip: server != 'http://10.0.2.2:18819',
  );
}
