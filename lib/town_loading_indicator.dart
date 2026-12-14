import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

final _loading = ValueNotifier(false);
int _requests = 0;
int _hidden = 0;

void _refreshLoading() => _loading.value = _requests > 0 && _hidden == 0;

Future<T> hideLoadingWhile<T>(Future<T> Function() action) async {
  _hidden++;
  _refreshLoading();
  try {
    return await action();
  } finally {
    _hidden--;
    _refreshLoading();
  }
}

VoidCallback beginLoading() {
  _requests++;
  // A request can start while a route is being built.
  scheduleMicrotask(_refreshLoading);
  var finished = false;
  return () {
    if (finished) return;
    finished = true;
    _requests--;
    scheduleMicrotask(_refreshLoading);
  };
}

Future<T> trackLoading<T>(Future<T> Function() action) async {
  final finish = beginLoading();
  try {
    return await action();
  } finally {
    finish();
  }
}

final _backgroundRequest = Object();

Future<T> withoutLoadingOverlay<T>(Future<T> Function() action) =>
    runZoned(action, zoneValues: {_backgroundRequest: true});

class LoadingHttpClient extends http.BaseClient {
  final _client = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (Zone.current[_backgroundRequest] == true) return _client.send(request);
    final finish = beginLoading();
    try {
      final response = await _client.send(request);
      Stream<List<int>> body() async* {
        try {
          yield* response.stream;
        } finally {
          finish();
        }
      }

      return http.StreamedResponse(
        body(),
        response.statusCode,
        headers: response.headers,
        contentLength: response.contentLength,
        request: response.request,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } catch (_) {
      finish();
      rethrow;
    }
  }

  @override
  void close() => _client.close();
}

Widget buildLoadingOverlay(Widget navigator, {required bool visible}) => Stack(
  fit: StackFit.expand,
  children: [
    navigator,
    if (visible)
      ValueListenableBuilder<bool>(
        valueListenable: _loading,
        builder: (_, active, _) => active
            ? const IgnorePointer(child: Center(child: TownLoadingIndicator()))
            : const SizedBox.shrink(),
      ),
  ],
);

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
