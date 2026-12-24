import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'ui.dart';

LatLng? point(Map? data) {
  if (data?['lat'] is! num || data?['lon'] is! num) return null;
  return LatLng(
    (data!['lat'] as num).toDouble(),
    (data['lon'] as num).toDouble(),
  );
}

String coordinates(LatLng p) =>
    '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';
Map? zoneData(Map event) {
  try {
    final data = jsonDecode(event['zone'] ?? 'null');
    if (data is Map && point(data) != null && data['radius'] is num) {
      return data;
    }
  } catch (_) {}
  return null;
}

class AreaMap extends StatelessWidget {
  const AreaMap({
    super.key,
    required this.center,
    this.controller,
    this.radius,
    this.marker,
    this.choose,
    this.tag = 'Zone center',
    this.color = violet,
    this.height = 172,
  });
  final LatLng center;
  final MapController? controller;
  final double? radius;
  final LatLng? marker;
  final ValueChanged<LatLng>? choose;
  final String tag;
  final Color color;
  final double height;
  @override
  Widget build(BuildContext context) {
    final bounds = math.max(
      radius ?? 120,
      marker == null ? 0 : const Distance()(center, marker!),
    );
    final zoom =
        math.log(
          156543.03 *
              math.cos(center.latitude * math.pi / 180).abs() *
              height /
              (2.9 * bounds),
        ) /
        math.ln2;
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: controller,
              key: controller == null
                  ? ValueKey((center, radius, marker))
                  : null,
              options: MapOptions(
                initialCenter: controller == null ? center : marker!,
                initialZoom: choose != null && radius == null
                    ? 3.0
                    : zoom.clamp(1, 18).toDouble(),
                minZoom: 1,
                maxZoom: 19,
                backgroundColor: const Color(0xffdad7e5),
                interactionOptions: InteractionOptions(
                  flags: choose == null && controller == null
                      ? InteractiveFlag.none
                      : InteractiveFlag.drag |
                            InteractiveFlag.pinchZoom |
                            InteractiveFlag.doubleTapZoom,
                ),
                onTap: choose == null ? null : (_, p) => choose!(p),
              ),
              children: [
                ColorFiltered(
                  colorFilter: const ColorFilter.matrix([
                    .26,
                    .46,
                    .13,
                    0,
                    14,
                    .26,
                    .46,
                    .13,
                    0,
                    10,
                    .26,
                    .46,
                    .13,
                    0,
                    30,
                    0,
                    0,
                    0,
                    1,
                    0,
                  ]),
                  child: TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'in.phoneblackbox.phone_black_box',
                    maxNativeZoom: 19,
                  ),
                ),
                if (radius != null)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: center,
                        radius: radius!,
                        useRadiusInMeter: true,
                        color: color.withValues(alpha: .38),
                        borderColor: Color.lerp(color, bg, .5)!,
                        borderStrokeWidth: 2,
                      ),
                    ],
                  ),
                if (radius != null || marker != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: marker ?? center,
                        width: 34,
                        height: 34,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color.withValues(alpha: .35),
                            border: Border.all(color: white),
                          ),
                          child: Icon(
                            marker == null && radius != null
                                ? Icons.location_on
                                : Icons.circle,
                            size: marker == null ? 25 : 17,
                            color: ink,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Positioned(
            left: 10,
            top: 10,
            right: controller == null ? 10 : 64,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(fit: BoxFit.scaleDown, child: badge(tag, color)),
            ),
          ),
          Positioned(
            right: 4,
            bottom: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              color: Colors.white.withValues(alpha: .85),
              child: Text(
                '© OpenStreetMap contributors',
                style: type(10, color: bg),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdultPage extends StatelessWidget {
  const AdultPage({
    super.key,
    required this.zones,
    required this.alerts,
    required this.sharingControls,
    required this.liveFix,
    required this.invite,
    required this.openCheck,
    required this.edit,
  });
  final List<Map> zones;
  final Widget sharingControls;
  final Map? liveFix;
  final VoidCallback alerts, openCheck, invite;
  final ValueChanged<Map?> edit;
  @override
  Widget build(BuildContext context) {
    final empty = zones.isEmpty;
    final position = point(liveFix);
    Map? nearest;
    if (position != null) {
      var best = double.infinity;
      for (final zone in zones) {
        final distance = const Distance()(position, point(zone)!);
        if (distance < best) {
          best = distance;
          nearest = zone;
        }
      }
    }
    return PageFrame(
      tag: empty
          ? 'Standby'
          : zones.length == 1
          ? 'Zone active'
          : '${zones.length} zones active',
      accent: empty ? violet : lime,
      onAlerts: alerts,
      footer: action(
        empty ? 'Set safe zone' : 'Add safe zone',
        Icons.add_location_alt_outlined,
        () => edit(null),
      ),
      children: [
        intro(
          'Everyday protection',
          'Adult safety',
          'Start a fall check or get a reminder when you leave a safe zone.',
        ),
        if (position != null)
          box(
            pad: 0,
            child: MovingMap(position: position, zone: nearest),
          ),
        section('Safe zones'),
        if (empty)
          box(
            child: tile(
              Icons.my_location,
              'Choose a safe zone',
              'Search for a place or drop a pin on the map.',
              tap: () => edit(null),
            ),
          )
        else
          group([
            for (final zone in zones)
              tile(
                Icons.location_on_outlined,
                zone['name'],
                '${zone['radius'].round()} m radius · ${zone['share'] == true
                    ? "Location shared"
                    : zone['notifyExit'] == true
                    ? "Exit alerts shared"
                    : "Private"}',
                tap: () => edit(zone),
                end: IconButton(
                  tooltip: 'Edit ${zone['name']}',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => edit(zone),
                ),
              ),
          ]),
        space,
        section('Protection settings'),
        group([
          tile(
            Icons.monitor_heart_outlined,
            'Fall check',
            'Start a check manually or try a practice run.',
            tap: openCheck,
          ),
        ]),
        space,
        sharingControls,
        secondary('Invite or link an account', Icons.link, invite),
        secondary(
          'Android permissions',
          Icons.settings_outlined,
          () => bridge.invokeMethod('settings'),
        ),
      ],
    );
  }
}

class ZoneEditor extends StatefulWidget {
  const ZoneEditor({
    super.key,
    required this.zone,
    required this.close,
    required this.saved,
    this.removed,
    required this.canShare,
  });
  final Map? zone;
  final VoidCallback close;
  final ValueChanged<Map> saved;
  final ValueChanged<String>? removed;
  final bool canShare;
  @override
  State<ZoneEditor> createState() => _ZoneEditor();
}

class _ZoneEditor extends State<ZoneEditor> {
  late final name = TextEditingController(text: widget.zone?['name']);
  late double radius = (widget.zone?['radius'] as num?)?.toDouble() ?? 300;
  late LatLng? center = point(widget.zone);
  late bool share = widget.zone?['share'] == true;
  late bool notifyExit = widget.zone == null
      ? widget.canShare
      : widget.zone?['notifyExit'] == true;
  bool busy = false;
  String error = '';
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final location = await bridge.invokeMapMethod('currentLocation');
      if (mounted) {
        setState(() {
          center = point(location);
          placeLabel = 'Current location';
        });
      }
    } catch (e) {
      error = errorText(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? placeLabel;

  Future<void> searchPlaces() async {
    final result = await showDialog<Map>(
      context: context,
      builder: (_) => const _PlaceSearch(),
    );
    if (!mounted || result == null) return;
    setState(() {
      center = point(result);
      placeLabel = result['label'] as String;
      error = '';
      if (name.text.trim().isEmpty) {
        name.text = placeLabel!
            .split(',')
            .first
            .characters
            .take(120)
            .toString();
      }
    });
  }

  Future<void> remove() async {
    final zone = widget.zone!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove safe zone?'),
        content: Text(
          'Stop monitoring ${zone['name']}? Other safe zones will stay active.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => busy = true);
    try {
      await bridge.invokeMethod('zoneRemove', zone['id']);
      if (mounted) widget.removed!(zone['id']);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = errorText(e);
        });
      }
    }
  }

  Future<void> save() async {
    if (busy) return;
    if (center == null || name.text.trim().isEmpty) {
      setState(() => error = 'Choose a location and enter a zone name.');
      return;
    }
    final data = {
      if (widget.zone != null) 'id': widget.zone!['id'],
      'name': name.text.trim(),
      'lat': center!.latitude,
      'lon': center!.longitude,
      'radius': radius,
      'share': share,
      'notifyExit': notifyExit,
    };
    setState(() => busy = true);
    try {
      final id = await bridge.invokeMethod<String>('zoneAdd', data);
      if (mounted) widget.saved({...data, 'id': id});
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PageFrame(
    tag: 'Safe zone',
    onClose: widget.close,
    closeLabel: 'Cancel',
    footer: action('Save safe zone', Icons.check, busy ? null : save),
    children: [
      intro(
        'Adult safety   /   Safe zone',
        widget.zone == null ? 'Add safe zone' : 'Edit safe zone',
        'Search for a place or tap the map to drop a pin.',
      ),
      box(
        pad: 0,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: tile(
                Icons.search,
                'Search by place name',
                placeLabel ??
                    (center == null
                        ? 'Place, landmark or address'
                        : 'Saved location'),
                tap: busy ? null : searchPlaces,
              ),
            ),
            AreaMap(
              center: center ?? const LatLng(20.59, 78.96),
              radius: center == null ? null : radius,
              choose: busy
                  ? null
                  : (p) => setState(() {
                      center = p;
                      placeLabel = 'Pinned location';
                      error = '';
                    }),
              tag: center == null ? 'Tap to place pin' : 'Tap to move pin',
              height: 220,
            ),
          ],
        ),
      ),
      secondary(
        busy ? 'Please wait…' : 'Use current location',
        Icons.my_location,
        busy ? null : locate,
      ),
      title('Zone name'),
      const SizedBox(height: 8),
      TextField(
        controller: name,
        maxLength: 120,
        decoration: const InputDecoration(
          hintText: 'Park walks',
          counterText: '',
          suffixIcon: Icon(Icons.edit_outlined),
        ),
      ),
      gap,
      box(
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: title('Boundary radius')),
                title('${radius.round()} m', violet),
              ],
            ),
            Slider(
              value: radius,
              min: 100,
              max: math.max(500, radius),
              divisions: radius <= 500 ? 8 : null,
              onChanged: (v) => setState(() => radius = v.roundToDouble()),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                label('100 m'),
                label('${math.max(500, radius).round()} m'),
              ],
            ),
          ],
        ),
      ),
      tile(
        Icons.notifications_active_outlined,
        'Notify Care Circle on exit',
        widget.canShare
            ? 'Linked contacts get an exit alert. They need push enabled for a phone notification.'
            : 'Create an invitation on this phone and have a contact accept it to receive alerts.',
        end: Switch(
          value: share || notifyExit,
          onChanged: (v) => setState(() {
            notifyExit = v;
            if (!v) share = false;
          }),
        ),
      ),
      tile(
        Icons.location_on_outlined,
        'Share location snapshots',
        'Include the zone boundary and location on entry and exit. Live sharing shows the nearest shared zone.',
        end: Switch(
          value: share,
          onChanged: (v) => setState(() {
            share = v;
            if (v) notifyExit = true;
          }),
        ),
      ),
      if (widget.zone != null && widget.removed != null)
        secondary(
          'Remove safe zone',
          Icons.delete_outline,
          busy ? null : remove,
        ),
      if (error.isNotEmpty) detail(error, coral),
      secondary(
        'Android location settings',
        Icons.settings_outlined,
        () => bridge.invokeMethod('settings'),
      ),
    ],
  );
}

class CarePage extends StatelessWidget {
  const CarePage({
    super.key,
    required this.fetchLocation,
    required this.person,
    required this.close,
    required this.events,
  });
  final Future<dynamic> Function() fetchLocation;
  final Map person;
  final VoidCallback close;
  final List<Map> events;
  @override
  Widget build(BuildContext context) {
    final zone = events.map(zoneData).nonNulls.firstOrNull;
    final name = person['name'];
    return PageFrame(
      tag: 'Care partner',
      accent: muted,
      footer: action('Done', Icons.check, close),
      children: [
        intro(
          'Caregiver view',
          name,
          'Connected through an accepted invitation.',
        ),
        section('Live location'),
        LiveLocation(key: ValueKey(person['device']), fetch: fetchLocation),
        space,
        section('What $name shares'),
        group([
          tile(
            Icons.location_on_outlined,
            'Last zone event',
            zone == null
                ? 'No zone details shared yet'
                : '${zone['name']} · ${zone['radius'].round()} m radius',
          ),
          tile(
            Icons.notifications_none,
            'Notifications',
            'Shared incidents and enabled zone updates',
          ),
          tile(
            Icons.schedule,
            'Location access',
            'Live while enabled, plus shared event snapshots',
          ),
        ]),
        space,
        tile(
          Icons.lock_outline,
          '$name controls sharing',
          'You can view shared events. Only $name can change their zone or stop sharing.',
        ),
      ],
    );
  }
}

class LiveLocation extends StatefulWidget {
  const LiveLocation({super.key, required this.fetch});
  final Future<dynamic> Function() fetch;
  @override
  State<LiveLocation> createState() => _LiveLocationState();
}

class _LiveLocationState extends State<LiveLocation>
    with WidgetsBindingObserver {
  Timer? timer;
  Map? fix;
  String message = 'Checking location…';
  bool loading = false;
  int age = 0, generation = 0;
  int ageOf(Map data) =>
      (DateTime.now().millisecondsSinceEpoch - data['time'] as int) ~/ 1000;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    start();
  }

  void start() {
    refresh();
    timer = Timer.periodic(const Duration(seconds: 1), (tick) {
      if (fix != null) {
        setState(() {
          age = ageOf(fix!);
          if (age >= 30) {
            fix = null;
            message = 'Waiting for a fresh location.';
          }
        });
      }
      if (tick.tick % 2 == 0) refresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    timer?.cancel();
    generation++;
    loading = false;
    setState(() {
      fix = null;
      message = 'Checking location…';
    });
    if (state == AppLifecycleState.resumed) start();
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    final version = generation;
    try {
      final Map? next = (await widget.fetch().timeout(
        const Duration(seconds: 6),
      ))['fix'];
      if (!mounted || version != generation) return;
      if (next != null && fix != null && next['time'] < fix!['time']) return;
      setState(() {
        age = next == null ? 0 : ageOf(next);
        fix = age < 30 && point(next) != null ? next : null;
        message = next == null
            ? 'No live location. Your contact can start sharing in Adult safety.'
            : 'Waiting for a fresh location.';
      });
    } catch (e) {
      if (mounted && version == generation) {
        setState(() {
          if (e is TimeoutException || e is SocketException) {
            message = 'Reconnecting…';
            if (fix != null && ageOf(fix!) >= 30) fix = null;
          } else {
            fix = null;
            message = errorText(e);
          }
        });
      }
    } finally {
      if (version == generation) loading = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final position = point(fix);
    if (position == null) return detail(message);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MovingMap(position: position, zone: fix!['zone']),
        if (message == 'Reconnecting…' || age >= 10)
          detail(
            message == 'Reconnecting…' ? message : 'Waiting for fresh GPS…',
            orange,
          ),
        gap,
        detail(
          'Updated ${math.max(0, age)}s ago · ±${fix!['accuracy'].round()} m',
        ),
        secondary(
          'Open in Maps',
          Icons.map_outlined,
          () => bridge.invokeMethod('map', {
            'lat': position.latitude,
            'lon': position.longitude,
          }),
        ),
      ],
    );
  }
}

class MovingMap extends StatefulWidget {
  const MovingMap({super.key, required this.position, this.zone});
  final LatLng position;
  final Map? zone;
  @override
  State<MovingMap> createState() => _MovingMapState();
}

class _MovingMapState extends State<MovingMap>
    with SingleTickerProviderStateMixin {
  final controller = MapController();
  late LatLng start = widget.position;
  late LatLng pin = widget.position;
  late final AnimationController animation =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 850),
      )..addListener(() {
        final t = Curves.easeInOut.transform(animation.value);
        final end = widget.position;
        setState(() {
          pin = LatLng(
            start.latitude + (end.latitude - start.latitude) * t,
            start.longitude + (end.longitude - start.longitude) * t,
          );
        });
        controller.move(pin, controller.camera.zoom);
      });

  @override
  void didUpdateWidget(MovingMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position == widget.position) return;
    start = pin;
    if (MediaQuery.disableAnimationsOf(context) ||
        const Distance()(start, widget.position) > 500) {
      animation.stop();
      pin = widget.position;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.move(pin, controller.camera.zoom);
      });
    } else {
      animation.forward(from: 0);
    }
  }

  @override
  void dispose() {
    animation.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final center = point(widget.zone);
    final radius = (widget.zone?['radius'] as num?)?.toDouble();
    final distance = center == null
        ? null
        : const Distance()(center, widget.position);
    final outside = distance != null && radius != null && distance > radius;
    return Stack(
      children: [
        AreaMap(
          controller: controller,
          center: center ?? pin,
          marker: pin,
          radius: radius,
          height: 250,
          color: outside ? coral : lime,
          tag: center == null
              ? 'Live location'
              : '${outside ? "Outside" : "Inside"} · ${widget.zone!['name']}',
        ),
        Positioned(
          right: 8,
          top: 8,
          child: IconButton.filled(
            tooltip: 'Center on live location',
            icon: const Icon(Icons.my_location),
            onPressed: () => controller.move(pin, controller.camera.zoom),
          ),
        ),
      ],
    );
  }
}

class _PlaceSearch extends StatefulWidget {
  const _PlaceSearch();
  @override
  State<_PlaceSearch> createState() => _PlaceSearchState();
}

class _PlaceSearchState extends State<_PlaceSearch> {
  String query = '';
  bool loading = false;
  String? message;
  List<Map> matches = [];

  Future<void> search() async {
    if (loading || query.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      matches = [];
      message = null;
    });
    try {
      final places = await bridge
          .invokeListMethod<Map>('searchPlaces', query.trim())
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      matches = places ?? [];
      if (matches.isEmpty) {
        message = 'No matches. Try adding the city or drop a pin on the map.';
      }
    } catch (_) {
      message = 'Search unavailable. Try again or drop a pin on the map.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Find a place'),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            autofocus: true,
            enabled: !loading,
            decoration: const InputDecoration(
              labelText: 'Place name or address',
            ),
            textInputAction: TextInputAction.search,
            onChanged: (value) => setState(() {
              query = value;
              matches = [];
              message = null;
            }),
            onSubmitted: (_) => search(),
          ),
          if (loading) const LinearProgressIndicator(),
          if (message != null) Text(message!),
          for (final place in matches)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(place['label'] as String),
              onTap: () => Navigator.pop(context, place),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Back to map'),
      ),
      TextButton(
        onPressed: loading || query.trim().isEmpty ? null : search,
        child: const Text('Search'),
      ),
    ],
  );
}
