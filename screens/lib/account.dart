import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'ui.dart';

Future<dynamic> request(String path, {String? token, Map? body}) async {
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final req = await http.openUrl(
      body == null ? 'GET' : 'POST',
      Uri.parse(apiBase).resolve(path),
    );
    req.followRedirects = false;
    if (token != null) req.headers.set('authorization', 'Bearer $token');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    // Allow the hosted API to wake up on the first sign-in or registration.
    final timeout = path.startsWith('/auth/') ? 90 : 7;
    final res = await req.close().timeout(Duration(seconds: timeout));
    final data = jsonDecode(
      await utf8.decodeStream(res).timeout(const Duration(seconds: 8)),
    );
    if (res.statusCode >= 400) {
      throw StateError(data['error'] ?? 'Request failed');
    }
    return data;
  } finally {
    http.close(force: true);
  }
}

class Account extends StatefulWidget {
  const Account({super.key, required this.onKey});
  final Future<void> Function(String) onKey;
  @override
  State<Account> createState() => _Account();
}

class _Account extends State<Account> {
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController();
  bool register = false, busy = false, visible = false;
  String error = '';
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      if (register && name.text.trim().isEmpty) {
        throw StateError('Enter your name.');
      }
      if (!email.text.contains('@') || password.text.length < 12) {
        throw StateError(
          'Enter your email and a password of at least 12 characters.',
        );
      }
      final data = await request(
        '/auth/${register ? "register" : "login"}',
        body: {
          'email': email.text.trim(),
          'password': password.text,
          if (register) 'name': name.text.trim(),
        },
      );
      if (mounted) await widget.onKey(data['token']);
    } catch (e) {
      error = errorText(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageFrame(
    tag: 'Account',
    accent: muted,
    footer: action(
      busy
          ? 'Please wait…'
          : register
          ? 'Create account'
          : 'Sign in',
      Icons.login,
      busy ? null : submit,
    ),
    children: [
      HeroPanel(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: label('● Your safety account', ink),
          ),
          const SizedBox(height: 32),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              register ? 'Join\nRelay.' : 'Welcome\nback.',
              style: headline(46, bg),
            ),
          ),
          const SizedBox(height: 30),
          Text(
            register ? 'Set up your account.' : 'Sign in to your circle.',
            style: type(14, weight: 750, color: bg),
          ),
        ],
      ),
      const SizedBox(height: 30),
      section('Account details'),
      AnimatedSize(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 200),
        alignment: Alignment.topCenter,
        curve: Curves.easeOutCubic,
        child: register
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title('Full name'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: name,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'Your name',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  gap,
                ],
              )
            : const SizedBox.shrink(),
      ),
      title('Email address'),
      const SizedBox(height: 8),
      TextField(
        controller: email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
          hintText: 'you@example.com',
          prefixIcon: Icon(Icons.mail_outline),
        ),
      ),
      gap,
      title('Password'),
      const SizedBox(height: 8),
      TextField(
        controller: password,
        obscureText: !visible,
        onSubmitted: (_) => submit(),
        decoration: InputDecoration(
          hintText: register ? 'At least 12 characters' : 'Enter your password',
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            tooltip: visible ? 'Hide password' : 'Show password',
            onPressed: () => setState(() => visible = !visible),
            icon: Icon(
              visible
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        ),
      ),
      if (error.isNotEmpty) ...[
        gap,
        Text(error, style: type(14, color: coral)),
      ],
      TextButton(
        onPressed: busy
            ? null
            : () => setState(() {
                register = !register;
                error = '';
              }),
        child: Text(
          register
              ? 'Already registered? Sign in'
              : 'New here? Create an account',
        ),
      ),
      tile(
        Icons.verified_user_outlined,
        'Your location stays yours',
        'Signing in doesn’t share your location. You choose who receives alerts.',
      ),
      if (MediaQuery.viewInsetsOf(context).bottom > 0)
        action(
          register ? 'Create account' : 'Sign in',
          Icons.login,
          busy ? null : submit,
        ),
    ],
  );
}
