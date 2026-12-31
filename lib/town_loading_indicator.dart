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
    child: Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xfffff6d6),
        border: Border.all(color: const Color(0xffeddfaa)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2858441f),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: AnimatedBuilder(
          animation: _motion,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Image.asset(
              'assets/loading-icon.png',
              color: const Color(0xfffff6d6),
              colorBlendMode: BlendMode.modulate,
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
