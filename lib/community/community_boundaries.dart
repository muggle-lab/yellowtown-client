import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import '../catalog.dart';

// Inverse of the local grid used by tool/build_community_map.py.
NLatLng _geo(num x, num y) => NLatLng(39 - y / 10000, 124 + x / 8000);
Offset gridPoint(NLatLng p) =>
    Offset((p.longitude - 124) * 8000, (39 - p.latitude) * 10000);
NLatLngBounds mapBounds(Rect r) => NLatLngBounds(
  southWest: _geo(r.left, r.bottom),
  northEast: _geo(r.right, r.top),
);

List<NLatLng> _line(List points) => [
  for (int i = 0; i < points.length; i += 2) _geo(points[i], points[i + 1]),
];

class CommunityBoundaries {
  CommunityBoundaries(Map data)
    : title = (data['name'] as String)
          .split(' ')
          .last
          .replaceFirst('세종특별자치시', '세종시'),
      center = Offset(
        data['center'][0].toDouble(),
        data['center'][1].toDouble(),
      ),
      polygons = data['polygons'],
      overview = data['overview'],
      borders = data['borders'];
  final String title;
  final Offset center;
  final List polygons, overview, borders;

  NMarker marker(
    String id, {
    required bool selected,
    required NOverlayImage background,
    required ValueChanged<String> onSelect,
  }) {
    return NMarker(
        id: 'community-$id',
        position: _geo(center.dx, center.dy),
        icon: background,
        size: Size(
          18 + title.length * (selected ? 15.0 : 13.0),
          selected ? 30 : 26,
        ),
        anchor: NPoint.relativeCenter,
        caption: NOverlayCaption(
          text: title,
          textSize: selected ? 15 : 13,
          color: const Color(0xff232e3d),
          haloColor: Colors.transparent,
        ),
        captionAligns: const [NAlign.center],
        isHideCollidedMarkers: true,
        isHideCollidedSymbols: true,
        isForceShowIcon: selected,
        isForceShowCaption: selected,
      )
      ..setZIndex(selected ? 10 : 1)
      ..setOnTapListener((_) => onSelect(id));
  }

  // Each polygon starts with the outer ring, followed by its holes.
  Iterable<NAddableOverlay> overlays(
    String id, {
    required bool selected,
    required bool coarse,
    Color fill = const Color(0xff87cbbd),
    required ValueChanged<String> onSelect,
  }) sync* {
    final shapes = coarse ? overview : polygons;
    for (int i = 0; i < shapes.length; i++) {
      final List rings = shapes[i];
      yield NPolygonOverlay(
          id: 'region-$id-$i',
          coords: _line(rings.first),
          holes: rings.skip(1).map((r) => _line(r)).toList(),
          color: selected
              ? brandYellow.withValues(alpha: .32)
              : fill.withValues(alpha: .26),
          outlineColor: selected
              ? const Color(0xffb47a00)
              : const Color(0xbb52647a),
          outlineWidth: selected ? 3 : 1,
        )
        ..setZIndex(selected ? 1 : 0)
        ..setOnTapListener((_) => onSelect(id));
    }
    if (selected) {
      for (int i = 0; i < borders.length; i++) {
        yield NPolylineOverlay(
          id: 'district-$id-$i',
          coords: _line(borders[i]),
          width: 2,
          color: const Color(0xff805d10),
          pattern: const [6, 5],
        )..setZIndex(2);
      }
    }
  }
}
