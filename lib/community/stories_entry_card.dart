import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../catalog.dart';
import 'community_widgets.dart';

/// A question the home card suggests. Tapping it opens 동네이야기 with a
/// post draft that starts with this question.
class SuggestedQuestion {
  const SuggestedQuestion(this.text, this.topic);
  final String text;
  final String topic;
}

const suggestedQuestions = [
  SuggestedQuestion('지금 추가모집 중인 유치원 있나요?', '유치원'),
  SuggestedQuestion('주말에 진료 가능한 소아과 있을까요?', '병원'),
  SuggestedQuestion('유치원 vs 어린이집 고민입니다..', '유치원'),
];

/// 동네이야기 entry on the home map: a card whose question changes every
/// few seconds, in a shuffled order.
class StoriesEntryCard extends StatefulWidget {
  const StoriesEntryCard({
    super.key,
    required this.onAsk,
    required this.onOpen,
    this.questions = suggestedQuestions,
    this.interval = const Duration(seconds: 3),
    this.random,
    this.hint = '같은 고민, 이웃에게 물어보세요',
  });

  /// Guide line under the question.
  final String hint;

  /// Opens 동네이야기 and starts a post with the question.
  final ValueChanged<SuggestedQuestion> onAsk;

  /// Opens 동네이야기 without a draft.
  final VoidCallback onOpen;
  final List<SuggestedQuestion> questions;
  final Duration interval;
  final Random? random;

  /// Turns off the orbiting border. Widget tests set this because a
  /// repeating animation keeps `pumpAndSettle` from settling.
  static bool animateBorder = true;

  @override
  State<StoriesEntryCard> createState() => _StoriesEntryCardState();
}

class _StoriesEntryCardState extends State<StoriesEntryCard>
    with SingleTickerProviderStateMixin {
  /// One lap of the yellow segment around the border per question.
  late final AnimationController _orbit = AnimationController(
    vsync: this,
    duration: widget.interval,
  );

  late final List<SuggestedQuestion> _order = [...widget.questions]
    ..shuffle(widget.random ?? Random());
  int _index = 0;
  Timer? _timer;

  SuggestedQuestion get _current => _order[_index];

  @override
  void initState() {
    super.initState();
    if (_order.length > 1) {
      _timer = Timer.periodic(widget.interval, (_) {
        if (mounted) setState(() => _index = (_index + 1) % _order.length);
      });
    }
  }

  bool get _orbiting =>
      StoriesEntryCard.animateBorder &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_orbiting) {
      if (!_orbit.isAnimating) _orbit.repeat();
    } else {
      _orbit.stop();
    }
  }

  @override
  void dispose() {
    _orbit.dispose();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final orbiting = _orbiting;
    final question = Text(
      'Q. ${_current.text}',
      key: ValueKey(_current.text),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w800,
        color: Color(0xff232e3d),
      ),
    );
    return Semantics(
      container: true,
      label: '동네 이야기. ${_current.text}',
      // 노란 조각이 카드 테두리를 따라 돈다. 동작 줄이기면 테두리 전체를 칠한다.
      child: CustomPaint(
        foregroundPainter: _OrbitBorderPainter(
          progress: _orbit,
          full: !orbiting,
        ),
        child: Material(
          color: Colors.white,
          elevation: 6,
          shadowColor: Colors.black38,
          borderRadius: BorderRadius.circular(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Expanded(
                  child: InkWell(
                    key: const Key('ask-suggested-question'),
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(20),
                    ),
                    onTap: () => widget.onAsk(_current),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            '동네 이야기',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: noticeAccent,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ClipRect(
                            child: SizedBox(
                              height: 20,
                              width: double.infinity,
                              child: still
                                  ? Align(
                                      alignment: Alignment.centerLeft,
                                      child: question,
                                    )
                                  : AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 350,
                                      ),
                                      layoutBuilder: (current, previous) =>
                                          Stack(
                                            alignment: Alignment.centerLeft,
                                            children: [...previous, ?current],
                                          ),
                                      transitionBuilder: (child, animation) {
                                        final incoming =
                                            child.key ==
                                            ValueKey(_current.text);
                                        return SlideTransition(
                                          position: Tween(
                                            begin: Offset(0, incoming ? 1 : -1),
                                            end: Offset.zero,
                                          ).animate(animation),
                                          child: FadeTransition(
                                            opacity: animation,
                                            child: child,
                                          ),
                                        );
                                      },
                                      child: question,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.hint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xff596577),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Tooltip(
                    message: '동네 이야기 열기',
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: const Key('open-stories-feed'),
                        customBorder: const CircleBorder(),
                        onTap: widget.onOpen,
                        child: const SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 30,
                            color: brandYellow,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbitBorderPainter extends CustomPainter {
  _OrbitBorderPainter({required this.progress, required this.full})
    : super(repaint: progress);

  final Animation<double> progress;

  /// Paints the whole border instead of the moving segment.
  final bool full;

  static const _width = 3.0;
  static const _radius = 20.0;

  /// Share of the border the moving segment covers.
  static const _segment = .22;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = brandYellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..strokeCap = StrokeCap.round;
    final rect = (Offset.zero & size).deflate(_width / 2);
    final border = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          rect,
          const Radius.circular(_radius - _width / 2),
        ),
      );
    if (full) {
      canvas.drawPath(border, paint);
      return;
    }
    final metric = border.computeMetrics().first;
    final length = metric.length;
    final start = progress.value * length;
    final end = start + length * _segment;
    canvas.drawPath(metric.extractPath(start, end.clamp(0, length)), paint);
    if (end > length) {
      canvas.drawPath(metric.extractPath(0, end - length), paint);
    }
  }

  @override
  bool shouldRepaint(_OrbitBorderPainter oldDelegate) =>
      oldDelegate.full != full || oldDelegate.progress != progress;
}
