import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'incident_vote.dart';
import 'ui.dart';
import 'zones.dart';

class FallSetup extends StatelessWidget {
  const FallSetup({
    super.key,
    required this.contacts,
    required this.seconds,
    required this.driving,
    required this.locationAllowed,
    required this.settings,
    required this.close,
    required this.add,
    required this.practice,
    required this.begin,
  });
  final List<Map> contacts;
  final int seconds;
  final bool driving, locationAllowed;
  final VoidCallback settings;
  final VoidCallback close, add, practice;
  final VoidCallback? begin;

  @override
  Widget build(BuildContext context) => PageFrame(
    tag: 'Fall check',
    onClose: close,
    footer: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (driving)
          action('Back to adult safety', Icons.arrow_back, close)
        else if (contacts.isEmpty)
          action('Add contact', Icons.person_add_alt_1_outlined, add)
        else
          action('Start ${seconds}s fall check', Icons.timer_outlined, begin),
        secondary(
          'Practice without sending',
          Icons.play_circle_outline,
          practice,
        ),
      ],
    ),
    children: [
      intro(
        'Adult safety   /   Manual check',
        'Need help after a fall?',
        'You start this check yourself. Relay doesn’t detect falls automatically.',
        accent: orange,
      ),
      box(
        color: orange,
        pad: 19,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label('Your cancel window', ink),
            gap,
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('$seconds', style: headline(58, ink)),
                const SizedBox(width: 9),
                title('seconds', ink),
              ],
            ),
            gap,
            Text(
              'Cancel if you’re okay, or send immediately. When time runs out, Relay alerts your circle.',
              style: type(15, color: ink, weight: 600),
            ),
          ],
        ),
      ),
      space,
      section('Who will be alerted'),
      if (contacts.isEmpty)
        group([
          tile(
            Icons.person_add_alt_1_outlined,
            'Choose an emergency contact',
            'You can practice before adding someone.',
            tap: add,
          ),
        ])
      else
        group([
          for (final person in contacts)
            tile(
              person['number'] == null
                  ? Icons.inbox_outlined
                  : Icons.sms_outlined,
              person['name'],
              person['number'] == null
                  ? 'Relay inbox'
                  : 'SMS · ${person["number"]}',
            ),
        ]),
      gap,
      if (driving)
        detail('End your drive before starting a fall check.', orange)
      else if (contacts.isNotEmpty) ...[
        detail('“Relay: I may have fallen. Please check on me.”'),
        tile(
          locationAllowed
              ? Icons.location_on_outlined
              : Icons.location_off_outlined,
          locationAllowed ? 'Location enabled' : 'Location off',
          locationAllowed
              ? 'Relay includes a map link if a recent fix is available.'
              : 'You can send an alert without a map link. Tap to change permissions.',
          tap: settings,
        ),
      ],
    ],
  );
}

List<Map> _people(Map event, String key) =>
    List<Map>.from(jsonDecode(event[key] ?? '[]'));

String _whoReceives(Map event) {
  final names = [
    ..._people(event, 'recipients'),
    ..._people(event, 'linked'),
  ].map((p) => p['name'] as String?).nonNulls.toList();
  if (names.isEmpty) return 'Your safety circle';
  if (names.length == 1) return names.first;
  if (names.length == 2) return '${names.first} and ${names.last}';
  return '${names.first} and ${names.length - 1} others';
}

class CheckPage extends StatelessWidget {
  const CheckPage({
    super.key,
    required this.event,
    required this.fall,
    required this.cancel,
    required this.send,
  });
  final Map event;
  final bool fall;
  final VoidCallback cancel, send;
  @override
  Widget build(BuildContext context) {
    final total = event['seconds'] as int? ?? 20;
    final remaining =
        ((event['time'] +
                    total * 1000 -
                    DateTime.now().millisecondsSinceEpoch) /
                1000)
            .ceil()
            .clamp(0, total);
    final demo = const ['demo', 'demo_fall'].contains(event['kind']);
    return PageFrame(
      tag: demo
          ? 'Practice'
          : fall
          ? 'Fall check'
          : 'Safety check',
      accent: orange,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          action(
            'I’m okay · Cancel alert',
            Icons.verified_user_outlined,
            cancel,
          ),
          secondary(
            demo ? 'Preview help alert' : 'Send help alert now',
            Icons.send_outlined,
            send,
            color: coral,
          ),
        ],
      ),
      children: [
        label(fall ? '⚠ Possible fall' : '⚠ Possible crash', orange),
        const SizedBox(height: 12),
        Text(fall ? 'Did you fall?' : 'Are you okay?', style: headline(41)),
        const SizedBox(height: 12),
        detail(
          demo
              ? 'Practice check. No message will be sent.'
              : fall
              ? 'You started a fall check. Cancel if you’re okay.'
              : 'Your phone detected a sudden change in motion.',
        ),
        space,
        box(
          color: orange,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  label('Cancel window', ink),
                  const Icon(Icons.timer_outlined, color: ink, size: 19),
                ],
              ),
              gap,
              CustomPaint(
                painter: Art('timer', value: remaining / total),
                child: SizedBox.square(
                  dimension: 204,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('$remaining', style: headline(72, ink)),
                      label('Seconds left', ink),
                    ],
                  ),
                ),
              ),
              gap,
              Text(
                'No alert has been sent yet',
                style: type(14, color: ink, weight: 700),
              ),
            ],
          ),
        ),
        space,
        box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label('If the timer reaches zero'),
              gap,
              Text(
                demo
                    ? 'You’ll see a preview of the alert.'
                    : '${_whoReceives(event)} will get a ${fall ? "fall" : "crash"} alert${point(event) == null ? "." : " with a map link."}',
                style: type(16),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String eventTitle(Map e, List<Map> care) {
  final partner = care.where((p) => p['device'] == e['owner']).firstOrNull;
  final who = e['owner'] == null ? 'You' : partner?['name'] ?? 'A contact';
  final zone = zoneData(e)?['name'] ?? 'the safe zone';
  if (e['state'] == 'cancelled') return 'Check-in cancelled';
  return switch (e['kind']) {
    'zone_exit' => '$who left $zone',
    'zone_entry' => '$who entered $zone',
    'demo' => 'Practice safety check',
    'demo_fall' => 'Practice fall check',
    'fall' => e['owner'] == null ? 'Fall alert' : 'Fall alert from $who',
    _ => e['owner'] == null ? 'Crash alert' : 'Crash alert from $who',
  };
}

String stateText(Map event) => switch (event['state']) {
  'queued' => 'Waiting to sync',
  'synced' => 'Saved to server',
  'local' => 'Personal reminder',
  'cancelled' => 'Cancelled',
  'demo_complete' => 'Practice complete',
  _ => 'Shared with you',
};

enum InboxFilter { all, received, mine }

class InboxPage extends StatelessWidget {
  const InboxPage({
    super.key,
    required this.history,
    required this.inbox,
    required this.care,
    required this.close,
    required this.refresh,
    required this.message,
    required this.showCare,
    required this.invite,
    required this.view,
    required this.filter,
    required this.select,
  });
  final List<Map> history, inbox, care;
  final String message;
  final VoidCallback close, invite;
  final Future<void> Function() refresh;
  final ValueChanged<Map> showCare, view;
  final InboxFilter filter;
  final ValueChanged<InboxFilter> select;

  Future<void> connections(BuildContext context) async {
    final person = await showModalBottomSheet<Map>(
      context: context,
      backgroundColor: bg,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          children: [
            Text('Care Circle', style: headline(28)),
            gap,
            if (care.isEmpty)
              detail(
                'Accept an invitation to receive someone’s safety updates.',
              )
            else
              group([
                for (final p in care)
                  tile(
                    Icons.person_outline,
                    p['name'],
                    'View shared updates',
                    tap: () => Navigator.pop(ctx, p),
                  ),
              ]),
            gap,
            action(
              'Connect accounts',
              Icons.link,
              () => Navigator.pop(ctx, <String, dynamic>{}),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || person == null) return;
    if (person.isEmpty) {
      invite();
    } else {
      showCare(person);
    }
  }

  @override
  Widget build(BuildContext context) {
    final events = [
      if (filter != InboxFilter.mine) ...inbox,
      if (filter != InboxFilter.received) ...history,
    ]..sort((a, b) => b['time'].compareTo(a['time']));
    final now = DateTime.now();
    final days = <String, List<Map>>{};
    for (final event in events) {
      final date = DateTime.fromMillisecondsSinceEpoch(event['time']);
      final day = DateUtils.isSameDay(date, now)
          ? 'Today'
          : DateUtils.isSameDay(
              date,
              DateTime(now.year, now.month, now.day - 1),
            )
          ? 'Yesterday'
          : MaterialLocalizations.of(context).formatFullDate(date);
      (days[day] ??= []).add(event);
    }
    return PageFrame(
      tag: 'Inbox',
      onClose: close,
      children: [
        Row(
          children: [
            Expanded(child: Text('Inbox', style: headline(38))),
            IconButton(
              tooltip: 'Care Circle',
              onPressed: () => connections(context),
              icon: const Icon(Icons.group_outlined, color: violet),
            ),
            IconButton(
              tooltip: 'Refresh inbox',
              onPressed: refresh,
              icon: const Icon(Icons.refresh_rounded, color: violet),
            ),
          ],
        ),
        gap,
        box(
          pad: 4,
          radius: 16,
          child: Row(
            children: [
              for (final f in InboxFilter.values)
                Expanded(
                  flex: f == InboxFilter.all ? 2 : 3,
                  child: Semantics(
                    selected: filter == f,
                    button: true,
                    child: Material(
                      color: filter == f ? violet : panel,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => select(f),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          child: Text(
                            switch (f) {
                              InboxFilter.all => 'All',
                              InboxFilter.received => 'Received',
                              InboxFilter.mine => 'My activity',
                            },
                            textAlign: TextAlign.center,
                            style: type(
                              14,
                              weight: 700,
                              color: filter == f ? ink : muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (message.isNotEmpty) ...[gap, detail(message, orange)],
        if (events.isEmpty) ...[
          space,
          box(
            pad: 24,
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 30,
                  backgroundColor: raised,
                  child: Icon(
                    Icons.mark_email_read_outlined,
                    color: violet,
                    size: 30,
                  ),
                ),
                gap,
                title(
                  filter == InboxFilter.mine
                      ? 'No activity yet'
                      : 'No messages yet',
                ),
                const SizedBox(height: 8),
                Text(
                  filter == InboxFilter.mine
                      ? 'Your safety checks and zone reminders will appear here.'
                      : 'When someone shares a safety update with you, it will appear here.',
                  textAlign: TextAlign.center,
                  style: type(14, color: muted),
                ),
                if (filter != InboxFilter.mine && care.isEmpty) ...[
                  gap,
                  secondary('Connect accounts', Icons.link, invite),
                ],
              ],
            ),
          ),
        ],
        for (final day in days.entries) ...[
          space,
          section(day.key),
          group([
            for (final event in day.value)
              _InboxRow(event: event, care: care, open: () => view(event)),
          ]),
        ],
        space,
      ],
    );
  }
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({
    required this.event,
    required this.care,
    required this.open,
  });
  final Map event;
  final List<Map> care;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final received = event['owner'] != null;
    final sender = received
        ? (care
                  .where((p) => p['device'] == event['owner'])
                  .firstOrNull?['name'] ??
              'Care contact')
        : 'You';
    final zone = zoneData(event)?['name'] ?? 'the safe zone';
    final (icon, color, subject) = event['state'] == 'cancelled'
        ? (Icons.check_circle_outline, lime, 'Check-in cancelled')
        : switch (event['kind']) {
            'zone_exit' => (Icons.logout_rounded, orange, 'Left $zone'),
            'zone_entry' => (Icons.login_rounded, lime, 'Entered $zone'),
            'demo' || 'demo_fall' => (
              Icons.science_outlined,
              violet,
              eventTitle(event, care),
            ),
            'fall' => (Icons.accessibility_new_rounded, coral, 'Fall alert'),
            _ => (Icons.car_crash_outlined, coral, 'Crash alert'),
          };
    return Material(
      color: panel,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: color.withValues(alpha: .13),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          sender,
                          style: type(
                            14,
                            weight: 650,
                            color: received ? violet : muted,
                          ),
                        ),
                        Text(
                          clockTime(event['time']),
                          style: type(12, color: muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    title(subject),
                    const SizedBox(height: 4),
                    Text(
                      received
                          ? (point(event) == null
                                ? 'Shared with you'
                                : 'Location included')
                          : stateText(event),
                      style: type(
                        13,
                        color: event['state'] == 'queued' ? orange : muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: muted,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AlertDetail extends StatelessWidget {
  const AlertDetail({
    super.key,
    required this.event,
    required this.vote,
    required this.previewContacts,
    required this.close,
    required this.edit,
    required this.showCare,
    required this.care,
  });
  final Map event;
  final ValueChanged<Map> vote;
  final List<Map> previewContacts;
  final VoidCallback close, edit;
  final ValueChanged<Map> showCare;
  final List<Map> care;
  Future<void> launch(BuildContext context, String method, dynamic args) async {
    try {
      await bridge.invokeMethod(method, args);
    } catch (e) {
      if (context.mounted) notice(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = point(event), zone = zoneData(event), center = point(zone);
    final owner = event['owner'];
    final person = care.where((p) => p['device'] == owner).firstOrNull;
    final exit = event['kind'] == 'zone_exit';
    final time = clockTime(event['time']);
    if (exit || event['kind'] == 'zone_entry') {
      final distance = center != null && location != null
          ? const Distance()(center, location).round()
          : null;
      final radius = (zone?['radius'] as num?)?.round();
      final exitOnly =
          exit && (owner != null ? zone == null : zone?['share'] != true);
      return PageFrame(
        tag: owner == null ? 'Zone update' : 'Care update',
        accent: orange,
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            action(
              owner == null ? 'Got it' : 'Back to inbox',
              Icons.check,
              close,
            ),
            if (owner == null)
              secondary('Edit safe zone', Icons.location_on_outlined, edit)
            else if (person != null)
              secondary(
                'View live location',
                Icons.map_outlined,
                () => showCare(person),
              ),
          ],
        ),
        children: [
          intro(
            '${owner == null ? "Zone reminder" : "Care partner"}   /   $time',
            owner == null
                ? (exit ? 'Outside your zone' : 'Inside your zone')
                : eventTitle(event, care),
            distance != null && radius != null
                ? 'At $time, the recorded location was ${(distance - radius).abs()} m ${distance > radius ? "outside" : "inside"} the boundary.'
                : stateText(event),
            accent: orange,
          ),
          if (location != null || center != null)
            box(
              pad: 0,
              child: Column(
                children: [
                  if (location != null)
                    AreaMap(
                      center: center ?? location,
                      marker: location,
                      radius: radius?.toDouble(),
                      tag: exit ? 'Outside zone' : 'Inside zone',
                      color: exit ? orange : lime,
                      height: 198,
                    ),
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        for (final item in [
                          ('Zone radius', radius),
                          ('From center', distance),
                        ])
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                label(item.$1),
                                const SizedBox(height: 8),
                                Text(
                                  item.$2 == null ? '—' : '${item.$2} m',
                                  style: headline(
                                    24,
                                    item.$1 == 'From center' ? orange : white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          space,
          box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(
                  event['state'] == 'local'
                      ? 'Private reminder'
                      : 'Shared zone update',
                  orange,
                ),
                gap,
                title('A zone reminder'),
                const SizedBox(height: 6),
                detail(
                  event['state'] == 'local'
                      ? 'Only the time and event type sync to your account. Your location and zone stay on this phone.'
                      : exitOnly
                      ? 'Only the exit time and event type are shared. No location or boundary is included.'
                      : 'Location snapshots are shared with linked contacts.',
                ),
              ],
            ),
          ),
        ],
      );
    }
    final demo = const ['demo', 'demo_fall'].contains(event['kind']),
        fall = const ['fall', 'demo_fall'].contains(event['kind']),
        cancelled = event['state'] == 'cancelled';
    final sms = jsonDecode(event['sms'] ?? '{}') as Map;
    final phones = _people(event, 'recipients');
    final linked = _people(event, 'linked');
    final people = demo ? previewContacts : [...phones, ...linked];
    String delivery(Map person) {
      if (demo) return 'Preview';
      if (person['number'] != null) return sms[person['number']] ?? 'pending';
      return switch (person['shared']) {
        true => 'In inbox',
        false => 'Not shared',
        _ => event['state'] == 'synced' ? 'Saved' : 'Queued',
      };
    }

    final sent =
        people.isNotEmpty &&
        people.every((p) => const ['sent', 'In inbox'].contains(delivery(p)));
    final failed = people.any(
      (p) => const ['failed', 'Not shared'].contains(delivery(p)),
    );
    final heading = cancelled
        ? 'Alert cancelled.'
        : demo
        ? (fall ? 'Fall alert preview' : 'Alert preview')
        : owner != null
        ? (fall ? 'Fall alert' : 'Crash alert')
        : sent
        ? (fall ? 'Fall alert sent.' : 'Alert sent.')
        : failed
        ? 'Check delivery'
        : event['state'] == 'synced'
        ? 'Alert saved.'
        : 'Alert status';
    return PageFrame(
      tag: demo
          ? 'Practice'
          : fall
          ? 'Fall alert'
          : 'Safety alert',
      accent: coral,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          action(
            demo || owner != null || cancelled ? 'Done' : 'I’m safe now',
            Icons.check,
            close,
          ),
          if (!demo && !cancelled)
            secondary(
              'Open phone dialer',
              Icons.phone_outlined,
              () => launch(context, 'dial', ''),
              color: white,
            ),
        ],
      ),
      children: [
        intro(
          '${demo ? "Practice check" : stateText(event)}   /   $time',
          heading,
          demo
              ? 'This was a practice check. No alert was sent.'
              : cancelled
              ? 'You cancelled this check-in.'
              : owner != null
              ? eventTitle(event, care)
              : failed
              ? 'Some contacts couldn’t be reached. Check their status below.'
              : sent
              ? 'Your ${fall ? "fall" : "crash"} alert was sent to your circle.'
              : 'Check the status for each contact below.',
          accent: coral,
        ),
        if (cancelled && !demo && owner == null) ...[
          if (event['vote'] == null)
            secondary(
              'What actually happened?',
              Icons.how_to_vote_outlined,
              () => vote(event),
            )
          else
            tile(
              Icons.how_to_vote_outlined,
              'Your vote · ${incidentClasses[event['vote']]}',
              event['historySynced'] == true
                  ? 'Saved to your account'
                  : 'Saved on this phone · waiting to sync',
            ),
          space,
        ],
        if (location != null)
          box(
            pad: 0,
            child: Column(
              children: [
                AreaMap(
                  center: location,
                  marker: location,
                  tag: 'Event location',
                  color: coral,
                  height: 112,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: tile(
                    Icons.location_on_outlined,
                    coordinates(location),
                    'Open map',
                    tap: () => launch(context, 'map', {
                      'lat': location.latitude,
                      'lon': location.longitude,
                    }),
                  ),
                ),
              ],
            ),
          )
        else
          group([
            tile(
              Icons.location_off_outlined,
              demo ? 'Location preview' : 'Location unavailable',
              demo
                  ? 'A real alert includes a map link when a location is available.'
                  : 'No GPS snapshot for this event.',
            ),
          ]),
        if (!cancelled) ...[
          space,
          box(
            color: const Color(0xff27242f),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label('Help message', violet),
                gap,
                Text(
                  fall ? '“Relay: I may have fallen. Please check on me.”' : '“Relay: I may have been in a crash. Please check on me.”',
                  style: type(17),
                ),
                if (location != null) ...[
                  gap,
                  detail('Location attached', violet),
                ],
              ],
            ),
          ),
          for (final p in people)
            Padding(
              padding: const EdgeInsets.only(top: 15),
              child: Row(
                children: [
                  Expanded(child: title(p['name'])),
                  label(
                    delivery(p),
                    const ['sent', 'In inbox'].contains(delivery(p))
                        ? lime
                        : const ['failed', 'Not shared'].contains(delivery(p))
                        ? coral
                        : orange,
                  ),
                ],
              ),
            ),
          if (!demo && owner == null) ...[
            gap,
            if (!fall)
              secondary(
                'Export local sensor CSV',
                Icons.download_outlined,
                () => launch(context, 'export', event['id']),
              ),
          ],
          gap,
          if (!demo && owner == null)
            detail('Relay hasn’t called emergency services.'),
        ],
      ],
    );
  }
}
