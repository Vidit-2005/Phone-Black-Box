import 'package:flutter/material.dart';

import 'account.dart';
import 'screen_switcher.dart';
import 'ui.dart';

class SetupFlow extends StatefulWidget {
  const SetupFlow({super.key, required this.builder});
  final Widget Function(String token) builder;
  @override
  State<SetupFlow> createState() => _SetupFlow();
}

class _SetupFlow extends State<SetupFlow> {
  String? token;
  int stage = -1;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      token = await bridge.invokeMethod<String>('connection') ?? '';
      final saved = await bridge.invokeMethod<int>('setupStage') ?? 0;
      if (mounted) {
        setState(
          () => stage = token!.isNotEmpty
              ? 3
              : saved == 0
              ? 0
              : 1,
        );
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> advance(int next) async {
    await bridge.invokeMethod('saveSetupStage', next);
    if (mounted) setState(() => stage = next);
  }

  @override
  Widget build(BuildContext context) {
    if (stage < 0) {
      return Scaffold(
        body: Center(
          child: failed
              ? TextButton(
                  onPressed: restore,
                  child: const Text('Couldn’t load setup. Retry'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    return ScreenSwitcher(
      child: KeyedSubtree(key: ValueKey(stage), child: step()),
    );
  }

  Widget step() {
    if (stage == 3) return widget.builder(token!);
    if (stage == 1) {
      return Account(
        onKey: (key) async {
          await bridge.invokeMethod('pair', {'token': key, 'base': apiBase});
          token = key;
          await advance(3);
        },
      );
    }
    return PageFrame(
      tag: 'Welcome',
      footer: action(
        'Continue',
        Icons.verified_user_outlined,
        () => advance(1),
      ),
      children: [
        HeroPanel(
          road: true,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: label('● Phone Black Box', ink),
            ),
            space,
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Safer\njourneys.', style: headline(42, bg)),
            ),
            space,
            Text('Meet Relay', style: type(15, weight: 700, color: ink)),
          ],
        ),
        const SizedBox(height: 32),
        Text('How trip protection works', style: headline(29)),
        gap,
        group([
          tile(
            Icons.group_outlined,
            'Choose your circle',
            'Add a contact now or later. You’ll need one to start driving.',
          ),
          tile(
            Icons.directions_car_outlined,
            'Start your drive',
            'Your phone checks motion and location during your trip.',
          ),
          tile(
            Icons.timer_outlined,
            'Check in after an impact',
            'Cancel the countdown if you’re okay, or let Relay alert your contacts.',
          ),
        ]),
      ],
    );
  }
}
