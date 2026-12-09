import 'dart:async';
import 'package:flutter/widgets.dart';

DateTime seoulDate(DateTime instant) {
  final local = instant.toUtc().add(const Duration(hours: 9));
  return DateTime.utc(local.year, local.month, local.day);
}

Map<String, dynamic>? activeRecruitment(Object? periods, DateTime now) {
  if (periods is! List) return null;
  final day = seoulDate(now).toIso8601String().substring(0, 10);
  for (final period in periods.whereType<Map<String, dynamic>>()) {
    final start = period['starts_on'] as String?;
    final end = period['ends_on'] as String?;
    if (start != null &&
        end != null &&
        start.compareTo(day) <= 0 &&
        day.compareTo(end) <= 0) {
      return period;
    }
  }
  return null;
}

mixin SeoulDateObserver<T extends StatefulWidget> on State<T>
    implements WidgetsBindingObserver {
  Timer? _midnight;
  DateTime? _day;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkDate();
  }

  void _checkDate() {
    final now = DateTime.now().toUtc();
    final today = seoulDate(now);
    final changed = _day != null && _day != today;
    _day = today;
    _midnight?.cancel();
    _midnight = Timer(
      today.add(const Duration(hours: 15)).difference(now),
      _checkDate,
    );
    if (changed) onSeoulDateChanged();
  }

  void onSeoulDateChanged() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkDate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    super.dispose();
  }
}
