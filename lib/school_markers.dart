import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'public_map.dart';
import 'town_loading_indicator.dart';

// World-anchored Mercator cells keep groups stable during small pans.
Set<NMarker> schoolClusters(
  Set<NMarker> markers,
  double zoom,
  void Function(List<NMarker>, double) expand, {
  Set<String> expanded = const {},
}) {
  if (zoom >= 16) return markers;
  final scale = 256 * math.pow(2, zoom.floor()) / 72;
  final cells = <(int, int), List<NMarker>>{};
  final result = <NMarker>{};
  for (final m in markers) {
    if (expanded.contains(m.info.id)) {
      result.add(m..setZIndex(10));
      continue;
    }
    final p = m.position;
    final lat = p.latitude.clamp(-85.0, 85.0) * math.pi / 180;
    final x = (p.longitude + 180) / 360;
    final y = (1 - math.log(math.tan(math.pi / 4 + lat / 2)) / math.pi) / 2;
    final key = ((x * scale).floor(), (y * scale).floor());
    (cells[key] ??= []).add(m);
  }
  for (final entry in cells.entries) {
    final group = entry.value;
    if (group.length == 1) {
      result.add(group.single);
      continue;
    }
    final center = NLatLng(
      group.fold<double>(0, (sum, m) => sum + m.position.latitude) /
          group.length,
      group.fold<double>(0, (sum, m) => sum + m.position.longitude) /
          group.length,
    );
    result.add(
      NMarker(
        id: 'school-group-${entry.key.$1}-${entry.key.$2}',
        position: center,
        anchor: NPoint.relativeCenter,
        icon: const NOverlayImage.fromAssetImage(
          'assets/kindergarten-marker.png',
        ),
        size: const Size(52, 54),
        captionAligns: const [NAlign.center],
        isForceShowCaption: true,
        caption: NOverlayCaption(
          text: group.length.toString(),
          color: Colors.black,
          haloColor: Colors.transparent,
          textSize: 15,
        ),
      )..setOnTapListener((_) => expand(group, zoom)),
    );
  }
  return result;
}

// Only small selections bypass the grid. Large groups still fit the camera
// to their bounds, then split into smaller clusters at the new zoom.
class SchoolClusterSelection {
  static const _maxExpandedSchools = 6;
  Set<String> _ids = {};
  double _sourceZoom = 0;

  NLatLngBounds select(List<NMarker> group, double zoom) {
    _ids = group.length <= _maxExpandedSchools
        ? {for (final marker in group) marker.info.id}
        : <String>{};
    _sourceZoom = zoom;
    return NLatLngBounds.from(group.map((marker) => marker.position));
  }

  Set<NMarker> build(
    Set<NMarker> markers,
    double zoom,
    void Function(NLatLngBounds) focus,
  ) {
    if (_ids.isNotEmpty &&
        (zoom <= _sourceZoom + 0.01 ||
            !markers.any((marker) => _ids.contains(marker.info.id)))) {
      _ids.clear();
    }
    return schoolClusters(markers, zoom, (group, level) {
      focus(select(group, level));
    }, expanded: _ids);
  }

  Set<NMarker> forMap(
    NaverMapController map,
    Set<NMarker> markers,
    double zoom,
    EdgeInsets padding,
  ) => build(markers, zoom, (bounds) {
    final update = bounds.southWest == bounds.northEast
        ? NCameraUpdate.scrollAndZoomTo(target: bounds.center, zoom: 18)
        : NCameraUpdate.fitBounds(bounds, padding: padding);
    map.updateCamera(update);
  });
}

Future<List<Map<String, dynamic>>?> schoolRows(
  NLatLngBounds bounds, {
  required bool summary,
  required bool Function() current,
}) => withoutLoadingOverlay(() async {
  final rows = <Map<String, dynamic>>[];
  final limit = summary ? 1000 : 200;
  String? cursor;
  while (current()) {
    var query = Supabase.instance.client
        .from('kindergartens')
        .select(
          summary
              ? 'code,latitude,longitude,school_name:disclosure->>name'
              : 'code,${PublicMapData.recordColumns}',
        )
        .gte('latitude', bounds.southLatitude)
        .lte('latitude', bounds.northLatitude)
        .gte('longitude', bounds.westLongitude)
        .lte('longitude', bounds.eastLongitude);
    if (cursor != null) query = query.gt('code', cursor);
    final page = await query.order('code', ascending: true).limit(limit);
    if (!current()) return null;
    rows.addAll(page);
    if (page.length < limit) return rows;
    cursor = page.last['code'] as String;
  }
  return null;
});

Set<NMarker> summaryMarkers(
  List<Map<String, dynamic>> rows,
  void Function(String, NLatLng) tap,
) {
  final markers = <NMarker>{};
  for (final row in rows) {
    final point = NLatLng(
      (row['latitude'] as num).toDouble(),
      (row['longitude'] as num).toDouble(),
    );
    final code = row['code'] as String;
    markers.add(
      NMarker(
        id: 'kindergarten:$code',
        position: point,
        icon: const NOverlayImage.fromAssetImage(
          'assets/kindergarten-marker.png',
        ),
        size: const Size(36, 39.6),
        caption: NOverlayCaption(text: row['school_name'] as String? ?? '유치원'),
      )..setOnTapListener((_) => tap(code, point)),
    );
  }
  return markers;
}
