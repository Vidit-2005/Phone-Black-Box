import 'package:flutter/material.dart';

import 'incident_vote.dart';
import 'ui.dart';

String driveLabel(String? kind) => switch (kind) {
  null => 'Waiting for motion data',
  'crash' => 'Possible crash',
  _ => incidentClasses[kind] ?? 'Unclassified motion',
};

IconData driveIcon(String? kind) => switch (kind) {
  'turn' => Icons.turn_right_rounded,
  'sharp_turn' => Icons.turn_sharp_right_rounded,
  'braking' => Icons.slow_motion_video,
  'hard_braking' => Icons.report_outlined,
  'near_miss' => Icons.warning_amber_rounded,
  'bump' => Icons.show_chart_rounded,
  'pothole' => Icons.broken_image_outlined,
  'crash' => Icons.car_crash_outlined,
  'normal_driving' => Icons.directions_car_outlined,
  _ => Icons.sensors,
};

class DrivePage extends StatelessWidget {
  const DrivePage({
    super.key,
    required this.status,
    required this.signals,
    required this.trips,
    required this.alerts,
    required this.mode,
    required this.count,
    required this.seconds,
    required this.choose,
    required this.circle,
    required this.countdown,
    required this.start,
    required this.stop,
  });
  final Map status;
  final Map<String, List<double>> signals;
  final String mode;
  final int count, seconds;
  final VoidCallback trips, alerts, circle, countdown, stop;
  final VoidCallback? start;
  final ValueChanged<String> choose;

  Widget vehicle(String name, IconData icon) {
    final selected = name == mode;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: () => choose(name),
          child: box(
            color: selected ? const Color(0xff292633) : panel,
            border: selected ? violet : line,
            pad: 14,
            radius: 15,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(icon, color: selected ? violet : muted),
                    Icon(
                      selected
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: selected ? violet : muted,
                      size: 18,
                    ),
                  ],
                ),
                gap,
                title(name),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget signal(String key, String name, String unit, int digits, Color color) {
    final value = status[key] as num?;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        children: [
          CustomPaint(
            size: const Size(56, 20),
            painter: Art('signal', samples: signals[key]!, tint: color),
          ),
          const SizedBox(width: 13),
          Expanded(child: Text(name, style: type(14.5))),
          Text(
            value == null ? '—' : '${value.toStringAsFixed(digits)} $unit',
            style: const TextStyle(
              fontFamily: 'Mono',
              color: muted,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget stat(String name, String value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label(name, ink),
        const SizedBox(height: 5),
        Text(value, style: headline(25, ink)),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final active = status['active'] == true;
    final String? kind = status['driveClass'];
    final recent = List<Map>.from(status['recentEvents'] ?? []);
    final tint = switch (kind) {
      'normal_driving' => lime,
      'hard_braking' || 'near_miss' || 'sharp_turn' => orange,
      'crash' => coral,
      _ => violet,
    };
    final elapsed = status['tripSeconds'] as int? ?? 0;
    final clock = Duration(seconds: elapsed).toString().split('.').first;
    final speed = status['speed'] as num?;
    final available = status['sensors'] ?? 0;
    final online = signals.keys.where((k) => status[k] != null).length;
    return PageFrame(
      tag: active ? 'Monitoring' : 'Standby',
      accent: active ? lime : violet,
      onAlerts: alerts,
      footer: active
          ? action('End drive', Icons.stop_outlined, stop, dark: true)
          : action(
              start == null ? 'Checking ride…' : 'Start drive',
              Icons.sports_motorsports_outlined,
              start,
            ),
      children: active
          ? [
              Text('Drive in progress', style: headline(34)),
              const SizedBox(height: 10),
              label(
                '${status['vehicle'] ?? mode} mode   /   Started ${clockTime(DateTime.now().millisecondsSinceEpoch - elapsed * 1000)}',
              ),
              const SizedBox(height: 18),
              box(
                pad: 14,
                child: Row(
                  children: [
                    Icon(driveIcon(kind), size: 32, color: tint),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label('Live detection', tint),
                          const SizedBox(height: 4),
                          Text(
                            driveLabel(kind),
                            key: const ValueKey('liveDriveLabel'),
                            style: type(22, weight: 700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              gap,
              box(
                color: mint,
                pad: 18,
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        label('Current speed', ink),
                        label(speed == null ? 'GPS search' : '● GPS lock', ink),
                      ],
                    ),
                    gap,
                    Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        const SizedBox(width: double.infinity, height: 148),
                        CustomPaint(
                          size: const Size(264, 142),
                          painter: Art('speed', value: (speed ?? 0) / 120),
                        ),
                        Positioned(
                          bottom: 1,
                          child: Column(
                            children: [
                              Text(
                                speed == null ? '—' : '${speed.round()}',
                                style: headline(72, ink),
                              ),
                              label('km/h', ink),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [label('0', ink), label('120', ink)],
                      ),
                    ),
                    const Divider(height: 32, color: Color(0x3324232c)),
                    Row(
                      children: [
                        stat(
                          'Drive time',
                          elapsed >= 3600 ? clock : clock.substring(2),
                        ),
                        stat(
                          'Distance',
                          '${((status['distance'] ?? 0) / 1000).toStringAsFixed(1)} km',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              space,
              if (recent.isNotEmpty) ...[
                section('Recent events'),
                group([
                  for (final event in recent)
                    tile(
                      driveIcon(event['kind']),
                      driveLabel(event['kind']),
                      '',
                      end: detail(clockTime(event['time'], seconds: true)),
                    ),
                ]),
                space,
              ],
              section('Sensor signals', right: '$online online', accent: lime),
              group([
                signal('acceleration', 'Accelerometer', 'g', 2, lime),
                signal('gyro', 'Gyroscope', '°/s', 1, violet),
                signal('speed', 'GPS speed', 'km/h', 0, lime),
              ]),
            ]
          : [
              box(
                color: violet,
                pad: 0,
                child: AspectRatio(
                  aspectRatio: 1.60,
                  child: LayoutBuilder(
                    builder: (context, c) => Stack(
                      children: [
                        Positioned(
                          right: 5,
                          top: 14,
                          bottom: 5,
                          width: c.maxWidth * .53,
                          child: const CustomPaint(painter: Art('road')),
                        ),
                        Positioned(
                          left: 20,
                          top: 19,
                          child: label('● Pre-drive check', ink),
                        ),
                        Positioned(
                          left: 19,
                          top: c.maxHeight * .28,
                          width: c.maxWidth * .53,
                          child: FittedBox(
                            alignment: Alignment.centerLeft,
                            fit: BoxFit.scaleDown,
                            child: Text(
                              available == 3
                                  ? 'Ready to\nroll.'
                                  : 'Check\nsensors',
                              style: headline(48, ink),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 20,
                          bottom: 18,
                          child: Row(
                            children: [
                              const Icon(
                                Icons.monitor_heart_outlined,
                                color: ink,
                                size: 17,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                '$available of 3 sensors ready',
                                style: type(13.5, color: ink, weight: 750),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (available != 3) ...[
                gap,
                detail(
                  'Unavailable: ${status['missingSensors'] ?? 'Checking sensors…'}',
                  coral,
                ),
              ],
              space,
              group([
                tile(
                  Icons.history,
                  'Previous rides',
                  'View all saved rides and detected events',
                  tap: trips,
                ),
              ]),
              const SizedBox(height: 24),
              section('01 / Vehicle mode'),
              Row(
                children: [
                  vehicle('Car', Icons.directions_car_outlined),
                  const SizedBox(width: 10),
                  vehicle('Two-wheeler', Icons.two_wheeler),
                ],
              ),
              const SizedBox(height: 34),
              section('02 / Safety checks'),
              group([
                tile(
                  Icons.group_outlined,
                  'Safety circle',
                  count == 0
                      ? 'Add a contact before driving'
                      : '$count emergency contact${count == 1 ? "" : "s"}',
                  tap: circle,
                ),
                tile(
                  Icons.timer_outlined,
                  'Alert countdown',
                  '$seconds seconds to cancel',
                  tap: countdown,
                ),
              ]),
              if (status['status'] == 'Required motion sensor unavailable' ||
                  status['status'] == 'GPS unavailable')
                detail(status['status'], coral),
            ],
    );
  }
}

class Countdown extends StatefulWidget {
  const Countdown({
    super.key,
    required this.seconds,
    required this.alerts,
    required this.save,
  });
  final int seconds;
  final VoidCallback alerts;
  final ValueChanged<int> save;
  @override
  State<Countdown> createState() => _Countdown();
}

class _Countdown extends State<Countdown> {
  late int value = widget.seconds;
  Widget change(int by) => IconButton.outlined(
    style: IconButton.styleFrom(
      foregroundColor: ink,
      side: const BorderSide(color: Color(0x7724232c)),
      fixedSize: const Size.square(46),
    ),
    onPressed: value + by < 5 || value + by > 120
        ? null
        : () => setState(() => value += by),
    icon: Icon(by < 0 ? Icons.remove : Icons.add),
  );
  @override
  Widget build(BuildContext context) => PageFrame(
    tag: 'Preferences',
    onAlerts: widget.alerts,
    footer: action('Save countdown', Icons.check, () => widget.save(value)),
    children: [
      intro(
        'Alert preferences',
        'Alert countdown',
        'Give yourself time to cancel a false alarm before your safety circle is notified.',
      ),
      box(
        color: violet,
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                label('Cancel window', ink),
                label('Default 20 s', ink),
              ],
            ),
            gap,
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                change(-1),
                Column(
                  children: [
                    Text('$value', style: headline(65, ink)),
                    title('seconds', ink),
                  ],
                ),
                change(1),
              ],
            ),
            gap,
            Row(
              children: [
                for (final n in [10, 20, 30, 60])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: value == n ? ink : Colors.white30,
                          foregroundColor: value == n ? white : ink,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        onPressed: () => setState(() => value = n),
                        child: Text('$n s'),
                      ),
                    ),
                  ),
              ],
            ),
            gap,
            Text(
              'Use + or − for a custom time (5–120 s).',
              style: type(13.5, color: ink),
            ),
          ],
        ),
      ),
      space,
      section('How the countdown works'),
      group([
        tile(
          Icons.sensors,
          'Possible impact',
          'A sudden motion starts a check-in.',
          index: '01',
          accent: lime,
        ),
        tile(
          Icons.timer_outlined,
          'Time to respond',
          'Cancel the alert or send it immediately.',
          index: '02',
          accent: orange,
        ),
        tile(
          Icons.send_outlined,
          'No response?',
          'Relay sends your alert and available location.',
          index: '03',
        ),
      ]),
    ],
  );
}

class DemoPage extends StatefulWidget {
  const DemoPage({super.key, required this.close});
  final VoidCallback close;
  @override
  State<DemoPage> createState() => _DemoPage();
}

class _DemoPage extends State<DemoPage> {
  String sample = 'normal_driving', result = '';
  @override
  Widget build(BuildContext context) => PageFrame(
    tag: 'Demo',
    onClose: widget.close,
    children: [
      intro(
        'On-device model',
        'Project demo',
        'Classify a recorded drive sample without creating an incident.',
      ),
      DropdownButtonFormField(
        initialValue: sample,
        decoration: const InputDecoration(labelText: 'Recorded label'),
        items: [
          for (final key in incidentClasses.keys)
            DropdownMenuItem(value: key, child: Text(key.replaceAll('_', ' '))),
        ],
        onChanged: (v) => setState(() {
          sample = v!;
          result = '';
        }),
      ),
      space,
      action('Classify sample', Icons.play_arrow, () async {
        try {
          final data = await bridge.invokeMethod('replay', sample);
          if (mounted) {
            setState(() => result = '${data['id']} · ${data['prediction']}');
          }
        } catch (e) {
          if (context.mounted) notice(context, errorText(e));
        }
      }),
      if (result.isNotEmpty) ...[
        space,
        section('Model prediction'),
        box(child: title(result)),
      ],
    ],
  );
}

class TripHistory extends StatefulWidget {
  const TripHistory({super.key, required this.close, this.trip, this.select});
  final VoidCallback close;
  final Map? trip;
  final ValueChanged<Map>? select;

  @override
  State<TripHistory> createState() => _TripHistoryState();
}

class _TripHistoryState extends State<TripHistory> {
  late Future<List?> data = load();

  Future<List?> load() => widget.trip == null
      ? bridge.invokeListMethod('tripHistory')
      : bridge.invokeListMethod('tripEvents', widget.trip!['id']);

  String stamp(int ms) {
    final date = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${MaterialLocalizations.of(context).formatMediumDate(date)} ${date.year} · ${clockTime(ms)}';
  }

  String distance(Map t) => t['distance'] == null
      ? 'Distance unavailable'
      : '${(t['distance'] / 1000).toStringAsFixed(2)} km';

  String duration(Map t) =>
      Duration(seconds: t['seconds']).toString().split('.').first;
  String count(Map t) => "${t['count']} event${t['count'] == 1 ? '' : 's'}";

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    return FutureBuilder<List?>(
      future: data,
      builder: (context, snapshot) {
        final rows = List<Map>.from(snapshot.data ?? []);
        return PageFrame(
          tag: 'Drive',
          onClose: widget.close,
          children: [
            Text(
              trip == null ? 'Previous rides' : 'Trip details',
              style: headline(34),
            ),
            gap,
            if (snapshot.hasError)
              action(
                'Retry loading trips',
                Icons.refresh,
                () => setState(() => data = load()),
              )
            else if (snapshot.connectionState != ConnectionState.done)
              const Center(child: CircularProgressIndicator())
            else if (trip == null) ...[
              detail(
                rows.isEmpty
                    ? 'Your first drive will appear here when monitoring ends.'
                    : '${rows.length} saved on this phone · Most recent first',
              ),
              gap,
              for (final t in rows) ...[
                group([
                  tile(
                    t['vehicle'] == 'Car'
                        ? Icons.directions_car_outlined
                        : Icons.two_wheeler,
                    stamp(t['started']),
                    "${t['vehicle']} · ${duration(t)} · ${distance(t)}\n${count(t)}${t['finished'] ? '' : ' · Interrupted'}",
                    tap: () => widget.select!(t),
                  ),
                ]),
                gap,
              ],
            ] else ...[
              detail(
                "${trip['vehicle']} · ${trip['finished'] ? 'Completed' : 'Interrupted'}",
              ),
              gap,
              group([
                tile(Icons.play_arrow, 'Started', stamp(trip['started'])),
                tile(
                  Icons.stop_outlined,
                  trip['finished'] ? 'Ended' : 'Last saved',
                  stamp(trip['started'] + trip['seconds'] * 1000),
                ),
                tile(Icons.timer_outlined, 'Duration', duration(trip)),
                tile(Icons.route_outlined, 'Distance', distance(trip)),
                tile(
                  Icons.speed,
                  'Peak recorded speed',
                  trip['peak'] == null
                      ? 'Speed unavailable'
                      : "${trip['peak'].toStringAsFixed(1)} km/h",
                ),
              ]),
              space,
              section('Detected events · ${rows.length}'),
              if (rows.isEmpty)
                detail('No driving events were recorded.')
              else
                group([
                  for (final event in rows)
                    tile(
                      driveIcon(event['kind']),
                      driveLabel(event['kind']),
                      clockTime(event['time'], seconds: true),
                    ),
                ]),
            ],
          ],
        );
      },
    );
  }
}
