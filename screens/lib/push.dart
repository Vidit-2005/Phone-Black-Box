import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Android displays notification payloads itself while the app is backgrounded.
/// Only fetch private event details through the authenticated inbox.
class ContactPush {
  ContactPush(this.register, this.onAlert, this.onOpen);

  final Future<bool> Function(String token) register;
  final void Function(bool zoneExit) onAlert;
  final void Function() onOpen;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  bool _closed = false;
  String? _registered;
  final status = ValueNotifier<String>('Checking push notifications…');

  void _report(String value) {
    if (_closed || status.value == value) return;
    status.value = value;
    if (kDebugMode) debugPrint('ContactPush: $value');
  }

  FirebaseMessaging? _client;
  late final Future<void> ready = _start();

  Future<void> _start() async {
    try {
      // Google Services generates the default Android options from google-services.json.
      final app = await Firebase.initializeApp();
      if (_closed || app.options.projectId != 'phone-black-box-eed88') {
        _report('Firebase is unavailable in this build.');
        return;
      }
      final client = _client = FirebaseMessaging.instance;
      _subscriptions.addAll([
        FirebaseMessaging.onMessage.listen((message) {
          if (message.notification != null) {
            onAlert(message.data['kind'] == 'zone_exit');
          }
        }),
        FirebaseMessaging.onMessageOpenedApp.listen((_) => onOpen()),
        // The existing API and stored recipients use FCM registration tokens.
        // ignore: deprecated_member_use
        client.onTokenRefresh.listen((_) => sync(), onError: (Object _) {}),
      ]);
      if (await client.getInitialMessage() != null && !_closed) onOpen();
      await sync();
    } catch (_) {
      _report('Firebase setup failed. Reopen the app.');
    }
  }

  Future<void> sync() async {
    final client = _client;
    if (_closed || client == null) return;
    try {
      final settings = await client.getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized) {
        _registered = null;
        _report('Tap to allow alerts from linked accounts.');
        return;
      }
      if (!client.isAutoInitEnabled) await client.setAutoInitEnabled(true);
      _report(await _upload(client));
    } on StateError catch (e) {
      _report(
        e.message == 'Pair this device first'
            ? 'Session expired. Sign in again to receive alerts.'
            : 'Server rejected push registration. Tap to retry.',
      );
    } on FirebaseException catch (e) {
      _report('Firebase registration failed (${e.code}). Tap to retry.');
    } catch (_) {
      _report('Could not register with the server. Tap to retry.');
    }
  }

  Future<String> _upload(FirebaseMessaging client) async {
    // Keep token mode until the server migrates to installation IDs.
    // ignore: deprecated_member_use
    final token = await client.getToken();
    if (_closed) return 'Push setup was interrupted. Try again.';
    if (token == null || token.isEmpty) {
      return 'No Firebase token received. Check Google Play services and retry.';
    }
    if (token == _registered) return 'Push enabled';
    if (!await register(token)) {
      return 'Push is disabled on the server. Check Inbox for updates.';
    }
    _registered = token;
    return 'Push enabled';
  }

  Future<String> enable() async {
    await ready;
    final client = _client;
    if (client == null) {
      return 'Firebase is unavailable in this build. Check Inbox for updates.';
    }
    final settings = await client.requestPermission();
    if (settings.authorizationStatus != AuthorizationStatus.authorized) {
      return 'Allow notifications in Android settings to receive alerts.';
    }
    _registered = null;
    await sync();
    return status.value;
  }

  void dispose() {
    _closed = true;
    status.dispose();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
  }
}
