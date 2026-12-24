import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account.dart';
import 'push.dart';
import 'alerts.dart';
import 'drive.dart';
import 'onboarding.dart';
import 'safety.dart';
import 'screen_switcher.dart';
import 'incident_vote.dart';
import 'ui.dart';
import 'zones.dart';

void main() => runApp(const BlackBox());

class BlackBox extends StatelessWidget {
  const BlackBox({super.key});
  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: const BorderSide(color: line),
    );
    return MaterialApp(
      title: 'Relay • Phone Black Box',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'DM',
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: violet,
          surface: panel,
          onSurface: white,
          onPrimary: bg,
          error: coral,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: panel,
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: const BorderSide(color: violet),
          ),
          hintStyle: type(15, color: muted),
          prefixIconColor: muted,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 15,
            vertical: 16,
          ),
        ),
        switchTheme: SwitchThemeData(
          thumbIcon: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? const Icon(Icons.check)
                : null,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? lime : line,
          ),
          thumbColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? bg : muted,
          ),
        ),
      ),
      home: SetupFlow(builder: (token) => Dashboard(token: token)),
    );
  }
}

enum Screen {
  drive,
  adult,
  circle,
  settings,
  add,
  invite,
  fall,
  alerts,
  detail,
  zone,
  countdown,
  care,
  demo,
  trips,
  tripDetails,
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.token, this.fetch = request});
  final String token;
  final Future<dynamic> Function(String, {String? token, Map? body}) fetch;
  @override
  State<Dashboard> createState() => _Dashboard();
}

class _Dashboard extends State<Dashboard> with WidgetsBindingObserver {
  late final push = ContactPush(
    (token) async => (await api('push', {'token': token}))['enabled'] == true,
    (zoneExit) {
      if (!mounted) return;
      reload();
      unawaited(
        bridge.invokeMethod<void>('foregroundAlert', zoneExit).catchError((
          Object _,
        ) {
          // Keep the in-app alert available if Android blocks notifications.
        }),
      );
      if (pending != null || page == Screen.alerts) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            zoneExit
                ? 'A linked contact left their safe zone.'
                : 'A linked account shared an event.',
          ),
          action: SnackBarAction(label: 'View', onPressed: openPush),
        ),
      );
    },
    openPush,
  );

  void openPush() {
    if (!mounted) return;
    setState(() => inboxFilter = InboxFilter.received);
    if (page == Screen.alerts || pending != null) {
      reload();
    } else {
      alerts();
    }
  }

  InboxFilter inboxFilter = InboxFilter.all;
  Map? chosenTrip;
  final pages = [Screen.drive];
  Screen get page => pages.last;
  bool goingBack = false;
  Timer? timer;
  String? get recipient => status['liveRecipient'];
  Map? get liveFix {
    final Map? fix = status['liveFix'];
    if (fix == null ||
        DateTime.now().millisecondsSinceEpoch - fix['time'] >= 30000) {
      return null;
    }
    return fix;
  }

  Widget get sharingControls => SharingControls(
    care: care,
    showCare: showCare,
    recipient: recipient,
    linked: linked,
    share: setSharing,
    sharingStatus: status['liveStatus'] ?? '',
  );

  Future<void> setSharing(String? device) async {
    try {
      await bridge.invokeMethod('liveShare', {
        'device': device,
        'name': linked.where((p) => p['device'] == device).firstOrNull?['name'],
      });
      await refresh();
    } catch (e) {
      if (mounted) notice(context, errorText(e));
    }
  }

  bool polling = false, starting = false, loaded = false;
  String? loadError;
  int seconds = 20, revision = 0;
  String mode = 'Car', networkMessage = '';
  List<Map> phones = [], linked = [], history = [], inbox = [], care = [];
  List<Map> zones = [];
  Map? editingZone, selected, contact, partner;
  Map status = {};
  final signals = <String, List<double>>{
    'speed': [],
    'acceleration': [],
    'gyro': [],
  };
  int get count => phones.length + linked.length;
  bool get active => status['active'] == true;
  Map? get pending =>
      history.where((e) => e['state'] == 'confirming').firstOrNull;
  Future<dynamic> api(String path, [Map? body]) =>
      widget.fetch('/v1/$path', token: widget.token, body: body);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    init();
  }

  @override
  void dispose() {
    push.dispose();
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && loaded) {
      push.sync();
      refresh();
      reload();
    }
  }

  Future<void> init() async {
    try {
      final prefs =
          await bridge.invokeMapMethod<String, dynamic>('preferences') ?? {};
      seconds = prefs['seconds'] ?? 20;
      mode = prefs['mode'] ?? 'Car';
      phones = List<Map>.from(jsonDecode(prefs['phones'] ?? '[]'));
      linked = List<Map>.from(jsonDecode(prefs['linked'] ?? '[]'));
      zones = List<Map>.from(
        jsonDecode(await bridge.invokeMethod<String>('zones') ?? '[]'),
      );
      await refresh();
      if (!mounted) return;
      setState(() => loaded = true);
      unawaited(push.ready);
      timer = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
      await reload();
    } catch (e) {
      if (mounted) setState(() => loadError = errorText(e));
    }
  }

  bool sameRows(List<Map> a, List<Map> b) =>
      a.length == b.length &&
      a.indexed.every((row) => mapEquals(row.$2, b[row.$1]));

  Future<void> refresh() async {
    if (polling) return;
    polling = true;
    try {
      final data = await bridge.invokeMapMethod<String, dynamic>('status');
      if (!mounted || data == null) return;
      final old = pending;
      final previous = history.firstOrNull;
      final nextStatus = Map<String, dynamic>.of(data);
      if (nextStatus.remove('openAlerts') == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) => openPush());
      }
      final events = List<Map>.from(nextStatus.remove('history') ?? []);
      // Keep polling for alerts, even on idle screens. A live countdown
      // and sensor graphs still need a tick when the samples are identical.
      if (old == null &&
          !active &&
          mapEquals(status, nextStatus) &&
          sameRows(history, events)) {
        return;
      }
      if (old == null && events.any((e) => e['state'] == 'confirming')) {
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      setState(() {
        status = nextStatus;
        history = events;
        for (final key in signals.keys) {
          final sample = data[key] as num?;
          signals[key] = !active || sample == null
              ? []
              : [
                  ...signals[key]!.skip(signals[key]!.length >= 16 ? 1 : 0),
                  sample.toDouble(),
                ];
        }
        if (old != null && pending == null) {
          final updated = history
              .where((e) => e['id'] == old['id'])
              .firstOrNull;
          if (page == Screen.fall && old['kind'] == 'fall') pages.removeLast();
          if (updated != null && updated['state'] != 'cancelled') {
            selected = updated;
            pages.add(Screen.detail);
          } else if (updated != null &&
              const ['crash', 'fall'].contains(updated['kind'])) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => voteOn(updated),
            );
          }
        } else if (loaded &&
            history.isNotEmpty &&
            history.first['kind'] == 'zone_exit' &&
            previous?['id'] != history.first['id']) {
          goingBack = false;
          selected = history.first;
          pages.add(Screen.detail);
        }
      });
    } on PlatformException catch (e) {
      if (mounted && !loaded) notice(context, errorText(e));
    } finally {
      polling = false;
    }
  }

  Future<void> syncCircle() async {
    final version = ++revision;
    final result = List<Map>.from(await api('contacts'));
    if (!mounted || version != revision) return;
    if (recipient != null && !result.any((p) => p['device'] == recipient)) {
      setSharing(null);
    }
    await bridge.invokeMethod('savePreferences', {
      'linked': jsonEncode(result),
    });
    if (mounted &&
        version == revision &&
        (!sameRows(linked, result) || networkMessage.isNotEmpty)) {
      setState(() {
        linked = result;
        networkMessage = '';
      });
    }
  }

  Future<void> reload() async {
    try {
      await syncCircle();
      if (!mounted) return;
      final events = List<Map>.from(await api('inbox'));
      final partners = List<Map>.from(await api('care'));
      if (mounted && (!sameRows(inbox, events) || !sameRows(care, partners))) {
        setState(() {
          inbox = events;
          care = partners;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (e is StateError && e.message == 'Pair this device first') {
        await bridge.invokeMethod('savePreferences', {'linked': '[]'});
        if (!mounted) return;
        linked = [];
      }
      setState(
        () => networkMessage =
            'Unable to refresh linked accounts. Showing saved information.',
      );
    }
  }

  Future<void> voteOn(Map event) async {
    if (!mounted || pending != null || event['vote'] != null) return;
    final vote = await askIncidentVote(context);
    if (vote == null || !mounted) return;
    try {
      await bridge.invokeMethod('incidentVote', {
        'id': event['id'],
        'vote': vote,
      });
      await refresh();
      if (mounted && pending == null) {
        notice(context, 'Vote saved · ${incidentClasses[vote]}');
      }
    } catch (e) {
      if (mounted) notice(context, errorText(e));
    }
  }

  Future<void> command(String name, [dynamic arg]) async {
    try {
      await bridge.invokeMethod(name, arg);
      if (mounted) await refresh();
    } catch (e) {
      if (mounted) notice(context, errorText(e));
    }
  }

  void editZone(Map? value) {
    editingZone = value;
    open(Screen.zone);
  }

  void open(Screen next) {
    if (page == next) return;
    setState(() {
      goingBack = false;
      pages.add(next);
    });
    if (next == Screen.alerts || next == Screen.circle) reload();
  }

  void pop() {
    if (pages.length == 1) return;
    setState(() {
      goingBack = true;
      pages.removeLast();
    });
  }

  void tab(int index) {
    if (page.index == index) {
      if (page == Screen.circle || page == Screen.adult) reload();
      return;
    }
    setState(() {
      goingBack = pages.length > 1;
      pages
        ..clear()
        ..add(Screen.values[index]);
    });
    if (index == 1 || index == 2) reload();
  }

  Future<void> beginFall() async {
    if (starting || active || pending != null || count == 0) return;
    setState(() => starting = true);
    try {
      await command('startFall');
    } finally {
      if (mounted) setState(() => starting = false);
    }
  }

  Future<void> rideBlocked(String message, {String? settings}) async {
    final openSettings = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ride cannot start'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(settings == null ? 'OK' : 'Cancel'),
          ),
          if (settings != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Open settings'),
            ),
        ],
      ),
    );
    if (mounted && openSettings == true && settings != null) {
      await command(settings);
    }
  }

  Future<void> start() async {
    if (starting || !loaded || active) return;
    setState(() => starting = true);
    try {
      if (phones.isEmpty && linked.isNotEmpty) {
        try {
          await syncCircle();
        } on StateError {
          rethrow;
        } catch (_) {
          /* Previously verified contacts work offline. */
        }
      }
      if (!mounted || page != Screen.drive) return;
      if (count == 0) {
        final add = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          useSafeArea: true,
          builder: (ctx) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  intro(
                    'Safety circle',
                    'Add a contact first',
                    'You need at least one emergency contact to start a drive. You can still use the rest of Relay.',
                  ),
                  action(
                    'Add contact',
                    Icons.person_add_alt_1_outlined,
                    () => Navigator.pop(ctx, true),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Maybe later'),
                  ),
                ],
              ),
            ),
          ),
        );
        if (mounted && add == true) {
          contact = null;
          open(Screen.add);
        }
        return;
      }
      await refresh();
      if (!mounted || page != Screen.drive || active || pending != null) return;
      if (status['sensors'] != 3) {
        final missing = status['missingSensors'] as String?;
        final gps = missing == 'GPS';
        await rideBlocked(
          gps
              ? 'Turn on Location to enable GPS, then tap Start drive again.'
              : 'This ride requires an accelerometer, a gyroscope and GPS. Unavailable: ${missing ?? 'sensor status unknown'}.',
          settings: gps ? 'locationSettings' : null,
        );
        return;
      }
      try {
        await bridge.invokeMethod('start');
        if (mounted) await refresh();
      } on PlatformException catch (e) {
        if (!mounted) return;
        if (e.code != 'permission' && e.code != 'sensors') rethrow;
        await rideBlocked(
          e.message ?? 'Check permissions and sensors before starting.',
          settings: e.code == 'permission' ? 'settings' : null,
        );
      }
    } catch (e) {
      if (mounted) notice(context, errorText(e));
    } finally {
      if (mounted) setState(() => starting = false);
    }
  }

  Future<void> savePhones(List<Map> updated) async {
    await bridge.invokeMethod('savePreferences', {
      'phones': jsonEncode(updated),
    });
    if (mounted) setState(() => phones = updated);
  }

  Future<void> remove(Map person) async {
    if (active && count == 1) {
      notice(context, 'End your drive before removing the last contact.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove contact?'),
        content: Text('${person['name']} will leave your safety circle.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      if (person['device'] != null) {
        await api('contacts/remove', {'device': person['device']});
        if (mounted && recipient == person['device']) setSharing(null);
        revision++;
        final remaining = linked
            .where((p) => p['device'] != person['device'])
            .toList();
        await bridge.invokeMethod('savePreferences', {
          'linked': jsonEncode(remaining),
        });
        if (mounted) setState(() => linked = remaining);
      } else {
        await savePhones([...phones]..remove(person));
      }
    } catch (e) {
      if (mounted) notice(context, errorText(e));
    }
  }

  Widget get nav => SafeArea(
    top: false,
    child: Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: line)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          for (final (i, item) in const [
            (Icons.directions_car_outlined, 'Drive'),
            (Icons.shield_outlined, 'Adult safety'),
            (Icons.group_outlined, 'Circle'),
            (Icons.tune_rounded, 'Settings'),
          ].indexed)
            Expanded(
              child: Semantics(
                selected: pages.first.index == i,
                button: true,
                child: InkWell(
                  onTap: () => tab(i),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 160),
                        curve: Curves.easeOut,
                        width: 46,
                        height: 26,
                        decoration: BoxDecoration(
                          color: pages.first.index == i
                              ? const Color(0xff302c3c)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(
                          item.$1,
                          size: 19,
                          color: pages.first.index == i ? violet : muted,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.$2,
                        style: type(
                          11.5,
                          weight: pages.first.index == i ? 700 : 500,
                          color: pages.first.index == i ? violet : muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
  void practice(bool fall) {
    command('preview', fall ? 'fall' : 'crash');
  }

  void alerts() => open(Screen.alerts);
  void showCare(Map who) {
    partner = who;
    open(Screen.care);
  }

  void editContact(Map? who) {
    contact = who;
    open(Screen.add);
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded && loadError != null) {
      return PageFrame(
        tag: 'Setup',
        children: [
          detail(loadError!),
          gap,
          action('Try again', Icons.refresh, init),
        ],
      );
    }
    if (!loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final check = pending;
    if (check != null) {
      return PopScope(
        canPop: false,
        child: CheckPage(
          event: check,
          fall: const ['fall', 'demo_fall'].contains(check['kind']),
          cancel: () => command('cancel', check['id']),
          send: () => command('sendNow', check['id']),
        ),
      );
    }
    return PopScope(
      canPop: pages.length == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) pop();
      },
      child: ScreenSwitcher(
        back: goingBack,
        child: pages.length == 1 || page == Screen.countdown
            ? Scaffold(
                backgroundColor: bg,
                bottomNavigationBar: nav,
                body: ScreenSwitcher(
                  tabs: true,
                  child: KeyedSubtree(
                    key: PageStorageKey(page),
                    child: content(),
                  ),
                ),
              )
            : KeyedSubtree(key: ValueKey(page), child: content()),
      ),
    );
  }

  Widget content() {
    switch (page) {
      case Screen.trips:
        return TripHistory(
          close: pop,
          select: (trip) {
            chosenTrip = trip;
            open(Screen.tripDetails);
          },
        );
      case Screen.tripDetails:
        return TripHistory(close: pop, trip: chosenTrip);
      case Screen.drive:
        return DrivePage(
          status: status,
          signals: signals,
          trips: () => open(Screen.trips),
          alerts: alerts,
          mode: mode,
          count: count,
          seconds: seconds,
          choose: (v) async {
            await bridge.invokeMethod('savePreferences', {'mode': v});
            if (mounted) setState(() => mode = v);
          },
          circle: () => tab(2),
          countdown: () => open(Screen.countdown),
          start: starting ? null : start,
          stop: () => command('stop'),
        );
      case Screen.circle:
        return CirclePage(
          sharingControls: sharingControls,
          phones: phones,
          linked: linked,
          alerts: alerts,
          edit: editContact,
          remove: remove,
          invite: () => open(Screen.invite),
          refresh: reload,
          message: networkMessage,
        );
      case Screen.add:
        return AddContact(
          person: contact,
          close: pop,
          phones: phones,
          save: (updated) async {
            await savePhones(updated);
            if (mounted) pop();
          },
        );
      case Screen.invite:
        return Invitation(
          api: api,
          close: pop,
          refresh: reload,
          linked: linked,
          care: care,
          showCare: showCare,
        );
      case Screen.countdown:
        return Countdown(
          seconds: seconds,
          alerts: alerts,
          save: (value) async {
            await bridge.invokeMethod('savePreferences', {'seconds': value});
            if (mounted) {
              setState(() => seconds = value);
              pop();
            }
          },
        );
      case Screen.settings:
        return PageFrame(
          tag: 'Preferences',
          onAlerts: alerts,
          children: [
            intro(
              'Your preferences',
              'Settings',
              'Manage check-ins and connected accounts.',
            ),
            section('Protection'),
            group([
              tile(
                Icons.timer_outlined,
                'Alert countdown',
                '$seconds seconds to cancel',
                tap: () => open(Screen.countdown),
              ),
              ValueListenableBuilder<String>(
                valueListenable: push.status,
                builder: (_, pushStatus, _) => tile(
                  Icons.notifications_none,
                  'Push notifications',
                  pushStatus,
                  tap: () async {
                    try {
                      final message = await push.enable();
                      if (mounted) notice(context, message);
                    } catch (e) {
                      if (mounted) notice(context, errorText(e));
                    }
                  },
                ),
              ),
              tile(
                Icons.settings_outlined,
                'Android permissions',
                'Location, notifications and SMS',
                tap: () => command('settings'),
              ),
            ]),
            space,
            section('Connections'),
            group([
              tile(
                Icons.link,
                'Connect accounts',
                'Invite someone or accept a code',
                tap: () => open(Screen.invite),
              ),
              for (final p in care)
                tile(
                  Icons.people_outline,
                  p['name'],
                  'Care connection',
                  tap: () => showCare(p),
                ),
            ]),
            space,
            section('Try it out'),
            group([
              tile(
                Icons.health_and_safety_outlined,
                'Practice a safety check',
                'Try the countdown without sending alerts',
                tap: () => practice(false),
              ),
              tile(
                Icons.accessibility_new,
                'Practice a fall check',
                'Preview a possible fall',
                tap: () => practice(true),
              ),
              tile(
                Icons.science_outlined,
                'Project demo',
                'Run the driving classifier',
                tap: () => open(Screen.demo),
              ),
            ]),
          ],
        );
      case Screen.demo:
        return DemoPage(close: pop);
      case Screen.fall:
        return FallSetup(
          contacts: [...phones, ...linked],
          seconds: seconds,
          driving: active,
          locationAllowed: status['preciseLocation'] == true,
          settings: () => command('settings'),
          close: pop,
          add: () => editContact(null),
          practice: () => practice(true),
          begin: starting ? null : beginFall,
        );
      case Screen.adult:
        return AdultPage(
          sharingControls: sharingControls,
          liveFix: liveFix,
          invite: () => open(Screen.invite),
          zones: zones,
          alerts: alerts,
          openCheck: () => open(Screen.fall),
          edit: editZone,
        );
      case Screen.zone:
        return ZoneEditor(
          zone: editingZone,
          close: pop,
          canShare: linked.isNotEmpty,
          removed: (id) {
            zones.removeWhere((z) => z['id'] == id);
            pop();
          },
          saved: (value) {
            zones.removeWhere((z) => z['id'] == value['id']);
            zones.add(value);
            zones.sort(
              (a, b) =>
                  a['name'].toLowerCase().compareTo(b['name'].toLowerCase()),
            );
            pop();
          },
        );
      case Screen.care:
        return CarePage(
          fetchLocation: () =>
              api('location/view', {'device': partner!['device']}),
          person: partner!,
          close: pop,
          events: inbox.where((e) => e['owner'] == partner!['device']).toList(),
        );
      case Screen.alerts:
        return InboxPage(
          filter: inboxFilter,
          select: (value) => setState(() => inboxFilter = value),
          history: history,
          inbox: inbox,
          care: care,
          close: pop,
          refresh: reload,
          message: networkMessage,
          showCare: showCare,
          invite: () => open(Screen.invite),
          view: (event) {
            selected = event;
            open(Screen.detail);
          },
        );
      case Screen.detail:
        final current = history
            .where(
              (e) => selected!['owner'] == null && e['id'] == selected!['id'],
            )
            .firstOrNull;
        return AlertDetail(
          vote: voteOn,
          event: {...selected!, ...?current},
          previewContacts: [...phones, ...linked],
          close: pop,
          edit: () {
            final id = zoneData(current ?? selected!)?['id'];
            final match = zones.where((z) => z['id'] == id).firstOrNull;
            if (match == null) {
              notice(context, 'This safe zone has been removed.');
              return;
            }
            editZone(match);
          },
          showCare: showCare,
          care: care,
        );
    }
  }
}
