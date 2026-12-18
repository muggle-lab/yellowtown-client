import 'dart:async';

import 'package:flutter/material.dart';

class PushBanner {
  OverlayEntry? _entry;

  void clear() {
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }

  void show(OverlayState overlay, String title, VoidCallback open) {
    clear();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _PushCard(
        title: title,
        close: (tapped) {
          if (_entry != entry) return;
          clear();
          if (tapped) open();
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }
}

class _PushCard extends StatefulWidget {
  const _PushCard({required this.title, required this.close});

  final String title;
  final ValueChanged<bool> close;

  @override
  State<_PushCard> createState() => _PushCardState();
}

class _PushCardState extends State<_PushCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide;
  late final Timer _timer;
  double _drag = 0;

  @override
  void initState() {
    super.initState();
    _slide = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 180),
    )..forward();
    _timer = Timer(const Duration(seconds: 5), _dismiss);
  }

  void _dismiss() {
    _timer.cancel();
    _slide.reverse().whenComplete(() {
      if (mounted) widget.close(false);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xff202e40);
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, -1),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(_slide),
        child: SafeArea(
          bottom: false,
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 480),
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              child: Semantics(
                button: true,
                onDismiss: _dismiss,
                child: GestureDetector(
                  onVerticalDragStart: (_) => _drag = 0,
                  onVerticalDragUpdate: (event) => _drag += event.delta.dy,
                  onVerticalDragEnd: (event) {
                    if (_drag < -20 ||
                        event.velocity.pixelsPerSecond.dy < -300) {
                      _dismiss();
                    }
                  },
                  child: Material(
                    color: Colors.white,
                    elevation: 8,
                    shadowColor: const Color(0x55202e40),
                    borderRadius: BorderRadius.circular(22),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => widget.close(true),
                      child: Padding(
                        padding: const EdgeInsets.all(15),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: const Color(0xfffff7dc),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Image.asset(
                                'assets/loading-icon.png',
                                excludeFromSemantics: true,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '노란동네',
                                          style: TextStyle(
                                            color: ink,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '지금',
                                        style: TextStyle(
                                          color: Color(0xff657284),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    widget.title,
                                    style: const TextStyle(
                                      color: ink,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  const Text(
                                    '동네 이야기',
                                    style: TextStyle(
                                      color: Color(0xff505e70),
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
