import 'package:flutter/material.dart';

import 'ui.dart';

/// Keep the outgoing page visible during the fade, but never interactive.
class ScreenSwitcher extends StatelessWidget {
  const ScreenSwitcher({
    super.key,
    required this.child,
    this.back = false,
    this.tabs = false,
  });

  final Widget child;
  final bool back, tabs;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final offset = Offset(tabs ? 0 : (back ? -.065 : .065), 0);
    return ColoredBox(
      color: bg,
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: tabs ? 220 : 260),
        switchInCurve: const Interval(.28, 1, curve: Curves.easeOutCubic),
        switchOutCurve: const Interval(.72, 1, curve: Curves.easeIn),
        transitionBuilder: (page, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            textDirection: Directionality.of(context),
            position: Tween<Offset>(
              begin: page.key == child.key ? offset : -offset * .4,
              end: Offset.zero,
            ).animate(animation),
            child: _MotionPage(animation: animation, child: page),
          ),
        ),
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [
            for (final page in [...previous, ?current])
              ExcludeFocus(
                key: page.key,
                excluding: page != current,
                child: ExcludeSemantics(
                  excluding: page != current,
                  child: IgnorePointer(ignoring: page != current, child: page),
                ),
              ),
          ],
        ),
        child: child,
      ),
    );
  }
}

// Composite the page as a single texture while moving it. Drop the image
// as soon as the transition finishes so live content stays up to date.
class _MotionPage extends StatefulWidget {
  const _MotionPage({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_MotionPage> createState() => _MotionPageState();
}

class _MotionPageState extends State<_MotionPage> {
  final controller = SnapshotController();

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(update);
    update(widget.animation.status);
  }

  void update(AnimationStatus status) {
    controller.allowSnapshotting = status.isAnimating;
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(update);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    mode: SnapshotMode.permissive,
    controller: controller,
    autoresize: true,
    child: widget.child,
  );
}
