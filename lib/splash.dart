import 'package:flutter/material.dart';

import 'town_loading_indicator.dart';

class StartupSplash extends StatefulWidget {
  const StartupSplash({super.key, required this.child});
  final Widget child;

  @override
  State<StartupSplash> createState() => _StartupSplashState();
}

class _StartupSplashState extends State<StartupSplash>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1750),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
    } else if (_motion.isDismissed && !_motion.isAnimating) {
      _motion.forward();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  double progress(double start, double end) =>
      Interval(start, end, curve: Curves.easeOutCubic).transform(_motion.value);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    child: widget.child,
    builder: (context, child) {
      final playing = !_motion.isCompleted;
      return Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            excluding: playing,
            child: buildLoadingOverlay(child!, visible: !playing),
          ),
          if (playing)
            AbsorbPointer(
              child: Opacity(
                opacity: 1 - progress(.83, 1),
                child: ColoredBox(
                  color: Colors.white,
                  child: Center(
                    child: Semantics(
                      label: '노란동네',
                      excludeSemantics: true,
                      child: Transform.translate(
                        offset: Offset(0, 78 * (1 - progress(0, .32))),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/login-house.png',
                              width: 96,
                              height: 96,
                            ),
                            const SizedBox(height: 12),
                            for (var i = 0; i < 4; i++)
                              _letter(
                                '노란동네'[i],
                                progress(.12 + i * .12, .30 + i * .12),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _letter(String letter, double progress) => SizedBox(
    height: 36,
    child: Opacity(
      opacity: progress,
      child: Transform.translate(
        offset: Offset(0, 8 * (1 - progress)),
        child: FittedBox(
          child: Text(
            letter,
            style: const TextStyle(
              fontFamily: 'WantedSans',
              fontSize: 32,
              height: 1.125,
              fontWeight: FontWeight.w800,
              color: Color(0xff232e3d),
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    ),
  );
}
