import 'package:flutter/material.dart';

class TownLoadingIndicator extends StatefulWidget {
  const TownLoadingIndicator({super.key});

  @override
  State<TownLoadingIndicator> createState() => _TownLoadingIndicatorState();
}

class _TownLoadingIndicatorState extends State<TownLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      _motion.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: '불러오는 중',
    child: SizedBox.square(
      dimension: 64,
      child: Center(
        child: AnimatedBuilder(
          animation: _motion,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Image.asset(
              'assets/loading-icon.png',
              width: 48,
              height: 48,
              excludeFromSemantics: true,
            ),
          ),
          builder: (context, child) => Transform.translate(
            offset: Offset(0, -5 * Curves.easeInOut.transform(_motion.value)),
            child: child,
          ),
        ),
      ),
    ),
  );
}
