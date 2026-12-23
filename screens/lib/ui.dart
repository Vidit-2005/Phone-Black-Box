import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const bg = Color(0xff121318),
    panel = Color(0xff1f2027),
    raised = Color(0xff2a2c35);
const white = Color(0xfff6f5fa),
    muted = Color(0xffadafbd),
    line = Color(0xff393b46);
const violet = Color(0xffc5b4fa),
    lime = Color(0xffc5f48d),
    mint = Color(0xffd0efb3);
const orange = Color(0xffffbe70),
    coral = Color(0xffff9485),
    ink = Color(0xff24232c);
const bridge = MethodChannel('blackbox');
const apiBase = String.fromEnvironment(
  'API_BASE',
  defaultValue: 'https://phone-black-box.onrender.com',
);
const gap = SizedBox(height: 16);
const space = SizedBox(height: 24);

TextStyle type(
  double size, {
  Color color = white,
  int weight = 500,
  double height = 1.32,
  bool display = false,
}) => TextStyle(
  fontFamily: display ? 'Space' : 'DM',
  fontSize: size,
  color: color,
  height: height,
  fontVariations: [FontVariation('wght', weight.toDouble())],
  letterSpacing: display ? -size * .055 : -size * .015,
);
TextStyle headline(double size, [Color color = white]) =>
    type(size, color: color, weight: 700, height: 1.01, display: true);
Widget label(String s, [Color color = muted]) => Text(
  s.toUpperCase(),
  style: TextStyle(
    fontFamily: 'Mono',
    fontSize: 10.8,
    letterSpacing: .7,
    color: color,
    height: 1.3,
  ),
);
Widget detail(String s, [Color color = muted]) =>
    Text(s, style: type(14.5, color: color, height: 1.38, weight: 450));
Widget title(String s, [Color color = white]) =>
    Text(s, style: type(16.5, weight: 700, color: color));
Widget box({
  required Widget child,
  Color color = panel,
  double pad = 16,
  Color? border,
  double radius = 18,
}) => Container(
  width: double.infinity,
  clipBehavior: Clip.antiAlias,
  padding: EdgeInsets.all(pad),
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: border == null ? null : Border.all(color: border, width: 1.2),
  ),
  child: child,
);
Widget section(String text, {String? right, Color accent = violet}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Row(
    children: [
      Expanded(child: label(text)),
      if (right != null) label(right, accent),
    ],
  ),
);
Widget intro(
  String eyebrow,
  String heading,
  String description, {
  Color accent = violet,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 20),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      label(eyebrow, accent),
      const SizedBox(height: 7),
      Text(heading, style: headline(35)),
      if (description.isNotEmpty) ...[
        const SizedBox(height: 7),
        detail(description),
      ],
    ],
  ),
);
Widget action(
  String text,
  IconData icon,
  VoidCallback? onTap, {
  bool dark = false,
}) => FilledButton(
  onPressed: onTap,
  style: FilledButton.styleFrom(
    backgroundColor: dark ? panel : violet,
    foregroundColor: dark ? white : bg,
    minimumSize: const Size.fromHeight(54),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    side: dark ? const BorderSide(color: line) : null,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  ),
  child: Row(
    children: [
      if (icon == Icons.sports_motorsports_outlined)
        const CustomPaint(
          size: Size.square(21),
          painter: Art('wheel', tint: bg),
        )
      else
        Icon(icon, size: 21),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          text,
          style: type(16.5, color: dark ? white : bg, weight: 750),
        ),
      ),
      const Icon(Icons.arrow_forward_rounded, size: 21),
    ],
  ),
);
Widget secondary(
  String text,
  IconData icon,
  VoidCallback? tap, {
  Color color = violet,
}) => TextButton.icon(
  onPressed: tap,
  style: TextButton.styleFrom(
    foregroundColor: color,
    minimumSize: const Size(0, 48),
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(horizontal: 16),
  ),
  icon: Icon(icon, size: 20),
  label: Text(text, style: type(16, weight: 700, color: color)),
);
Widget tile(
  IconData icon,
  String name,
  String description, {
  VoidCallback? tap,
  Widget? end,
  Color accent = violet,
  String? index,
}) => InkWell(
  onTap: tap,
  borderRadius: BorderRadius.circular(14),
  child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 15),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .055),
            borderRadius: BorderRadius.circular(12),
          ),
          child: index == null
              ? Icon(icon, size: 20, color: accent)
              : label(index, accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(name),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(description, style: type(13.5, color: muted, weight: 450)),
              ],
            ],
          ),
        ),
        if (end != null || tap != null) ...[
          const SizedBox(width: 6),
          end ?? const Icon(Icons.chevron_right, size: 21, color: muted),
        ],
      ],
    ),
  ),
);
Widget group(List<Widget> rows) => box(
  pad: 0,
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 15),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: line),
          rows[i],
        ],
      ],
    ),
  ),
);
Widget badge(String text, Color color, {VoidCallback? close}) => Material(
  color: panel,
  borderRadius: BorderRadius.circular(30),
  child: InkWell(
    onTap: close,
    borderRadius: BorderRadius.circular(30),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            close == null ? Icons.circle : Icons.close_rounded,
            color: color,
            size: close == null ? 6 : 14,
          ),
          const SizedBox(width: 6),
          label(text, color),
        ],
      ),
    ),
  ),
);
Widget brand() => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Container(
      height: 30,
      width: 30,
      decoration: BoxDecoration(
        color: violet,
        borderRadius: BorderRadius.circular(9),
      ),
      child: const Icon(Icons.monitor_heart_outlined, color: bg, size: 21),
    ),
    const SizedBox(width: 7),
    Text('relay.', style: headline(33)),
  ],
);

class HeroPanel extends StatelessWidget {
  const HeroPanel({super.key, required this.children, this.road = false});
  final List<Widget> children;
  final bool road;
  @override
  Widget build(BuildContext context) => box(
    color: violet,
    pad: 0,
    child: Row(
      children: [
        Expanded(
          flex: 55,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(19, 19, 0, 19),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
        Expanded(
          flex: 45,
          child: Padding(
            padding: EdgeInsets.only(right: road ? 4 : 12),
            child: AspectRatio(
              aspectRatio: road ? 0.86 : 1,
              child: CustomPaint(painter: Art(road ? 'road' : 'orbit')),
            ),
          ),
        ),
      ],
    ),
  );
}

class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.tag,
    required this.children,
    this.onAlerts,
    this.onClose,
    this.accent = violet,
    this.footer,
    this.closeLabel = 'Close',
  });
  final String tag, closeLabel;
  final List<Widget> children;
  final VoidCallback? onAlerts, onClose;
  final Widget? footer;
  final Color accent;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: bg,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey(tag),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 15, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: brand(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (onClose != null)
                            badge(closeLabel, muted, close: onClose)
                          else if (tag.isNotEmpty)
                            badge(tag, accent),
                          if (onAlerts != null) ...[
                            const SizedBox(width: 7),
                            IconButton(
                              tooltip: 'Inbox',
                              onPressed: onAlerts,
                              style: IconButton.styleFrom(
                                backgroundColor: panel,
                                foregroundColor: violet,
                                minimumSize: const Size.square(48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                              icon: const Icon(
                                Icons.mail_outline_rounded,
                                size: 24,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 23),
                      ...children,
                    ],
                  ),
                ),
              ),
              if (footer != null &&
                  MediaQuery.viewInsetsOf(context).bottom == 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                  child: footer,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class Art extends CustomPainter {
  const Art(
    this.kind, {
    this.value = 1,
    this.samples = const [],
    this.tint = lime,
  });
  final String kind;
  final double value;
  final List<double> samples;
  final Color tint;
  @override
  void paint(Canvas c, Size size) {
    final p = Paint()..isAntiAlias = true;
    void stroke(Color color, double width) {
      p
        ..style = PaintingStyle.stroke
        ..color = color
        ..strokeWidth = width;
    }

    void fill(Color color) {
      p
        ..style = PaintingStyle.fill
        ..color = color;
    }

    if (kind == 'wheel') {
      c.scale(size.width / 24, size.height / 24);
      stroke(tint, 1.9);
      c.drawCircle(const Offset(12, 12), 9.2, p);
      c.drawCircle(const Offset(12, 12), 2, p);
      c.drawPath(
        Path()
          ..moveTo(3.5, 9)
          ..lineTo(10.2, 11.2)
          ..moveTo(13.8, 11.2)
          ..lineTo(20.5, 9)
          ..moveTo(12, 14)
          ..lineTo(12, 21),
        p,
      );
      return;
    }
    if (kind == 'signal') {
      if (samples.length < 2) {
        stroke(line, 1);
        c.drawLine(
          Offset(0, size.height / 2),
          Offset(size.width, size.height / 2),
          p,
        );
        return;
      }
      final min = samples.reduce(math.min), max = samples.reduce(math.max);
      final path = Path();
      for (int i = 0; i < samples.length; i++) {
        final x = i * size.width / (samples.length - 1),
            y =
                size.height *
                (.85 - .7 * (samples[i] - min) / math.max(.01, max - min));
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      stroke(tint, 1.7);
      c.drawPath(path, p);
      return;
    }
    if (kind == 'road') {
      c.scale(size.width / 180, size.height / 190);
      final path = Path()
        ..moveTo(23, 177)
        ..cubicTo(49, 151, 138, 160, 132, 127)
        ..cubicTo(128, 99, 44, 120, 52, 87)
        ..cubicTo(60, 57, 163, 73, 154, 45)
        ..cubicTo(151, 32, 100, 32, 164, 13);
      for (final shadow in [true, false]) {
        c.save();
        if (shadow) c.translate(-2, 5);
        for (final m in path.computeMetrics()) {
          final left = <Offset>[], right = <Offset>[];
          for (double i = 0; i < m.length; i += .6) {
            final tangent = m.getTangentForOffset(i)!;
            final width = 17 - 12.5 * i / m.length + (shadow ? 2 : 0);
            final normal =
                Offset(-tangent.vector.dy, tangent.vector.dx) * width;
            left.add(tangent.position + normal);
            right.add(tangent.position - normal);
          }
          fill(shadow ? const Color(0x66816ab3) : ink);
          c.drawPath(Path()..addPolygon([...left, ...right.reversed], true), p);
          if (shadow) continue;
          for (double i = 2; i < m.length; i += 17 - 10 * i / m.length) {
            stroke(lime, 3 - 1.6 * i / m.length);
            c.drawPath(m.extractPath(i, i + 8 - 5 * i / m.length), p);
          }
        }
        c.restore();
      }
      stroke(const Color(0x887263a3), 2);
      c.drawPath(
        Path()
          ..moveTo(8, 145)
          ..quadraticBezierTo(21, 138, 36, 137)
          ..moveTo(15, 137)
          ..lineTo(26, 133)
          ..moveTo(157, 137)
          ..quadraticBezierTo(170, 132, 170, 119)
          ..moveTo(168, 139)
          ..lineTo(175, 130)
          ..moveTo(104, 24)
          ..quadraticBezierTo(110, 15, 120, 15),
        p,
      );
      return;
    }
    final center = Offset(
      size.width / 2,
      kind == 'speed' ? size.height - 7 : size.height / 2,
    );
    final r = math.min(size.width / 2, center.dy) - 3;
    if (kind == 'orbit') {
      stroke(ink.withValues(alpha: .32), 1);
      for (final frac in [1.0, .36]) {
        c.drawCircle(center, r * frac, p);
      }
      for (int i = 0; i < 48; i++) {
        c.drawArc(
          Rect.fromCircle(center: center, radius: r * .7),
          i * math.pi / 24,
          .052,
          false,
          p,
        );
      }
      final offset = Offset(r * .78, r * .55);
      stroke(ink, 1.1);
      c.drawLine(center - offset, center + offset, p);
      for (final sign in [-1.0, 1.0]) {
        final point = center + offset * sign;
        fill(lime);
        c.drawCircle(point, 9, p);
        stroke(ink, 1.6);
        c.drawCircle(point, 9, p);
        fill(ink);
        c.drawCircle(point, 2.5, p);
      }
      fill(ink);
      c.drawCircle(center, 15, p);
      stroke(violet, 1.6);
      c.drawPath(
        Path()
          ..moveTo(center.dx - 11, center.dy)
          ..relativeLineTo(5, 0)
          ..relativeLineTo(3, -6)
          ..relativeLineTo(5, 12)
          ..relativeLineTo(3, -6)
          ..relativeLineTo(6, 0),
        p,
      );
      return;
    }
    final dial = kind == 'timer';
    if (dial) {
      stroke(ink.withValues(alpha: .25), 1);
      c.drawCircle(center, r - 15, p);
    }
    final count = dial ? 60 : 48;
    for (int i = 0; i < (dial ? count : count + 1); i++) {
      final angle = dial
          ? -math.pi / 2 + 2 * math.pi * i / count
          : math.pi + math.pi * i / count;
      final v = Offset(math.cos(angle), math.sin(angle));
      stroke(
        i / count < value || i == 0 ? ink : ink.withValues(alpha: .25),
        i % 5 == 0 ? 3.6 : 2.5,
      );
      c.drawLine(center + v * r, center + v * (r - (dial ? 11 : 22)), p);
    }
  }

  @override
  bool shouldRepaint(Art old) =>
      old.kind != kind ||
      old.value != value ||
      old.samples != samples ||
      old.tint != tint;
}

void notice(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
}

String errorText(Object e) => switch (e) {
  PlatformException ex => ex.message ?? 'This action is unavailable.',
  StateError ex => ex.message,
  _ => 'Could not connect. Check your connection and retry.',
};
String clockTime(int ms, {bool seconds = false}) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  final suffix = seconds ? ':${t.second.toString().padLeft(2, '0')}' : '';
  return '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')}$suffix ${t.hour < 12 ? "AM" : "PM"}';
}
