import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/community/community_boundaries.dart';

void main() {
  final Map data = jsonDecode(
    File('assets/community_map.json').readAsStringSync(),
  );
  test('전국 및 상세 경계가 닫힌 네이버 폴리곤이고 모든 구 경계는 점선이다', () {
    expect(data.length, 230);
    for (final coarse in [true, false]) {
      int grouped = 0;
      for (final String id in data.keys) {
        final shapes = CommunityBoundaries(data[id])
            .overlays(id, selected: true, coarse: coarse, onSelect: (_) {})
            .toList();
        expect(shapes.whereType<NPolygonOverlay>(), isNotEmpty);
        for (final p in shapes.whereType<NPolygonOverlay>()) {
          for (final ring in [p.coords, ...p.holes]) {
            expect(ring.first, ring.last);
            expect(ring.toSet().length, greaterThanOrEqualTo(3));
          }
        }
        final lines = shapes.whereType<NPolylineOverlay>();
        if ((data[id]['labels'] as List).length > 1) {
          grouped++;
          expect(lines, isNotEmpty);
        } else {
          expect(lines, isEmpty);
        }
        for (final line in lines) {
          expect(line.pattern, [6, 5]);
          expect(line.coords.toSet().length, greaterThanOrEqualTo(2));
        }
      }
      expect(grouped, 13);
    }
  });
  test('안양시 위경도와 선택 전후 색상', () {
    final area = CommunityBoundaries(data['41170']);
    NPolygonOverlay polygon(bool active) =>
        area
                .overlays(
                  '41170',
                  selected: active,
                  coarse: false,
                  onSelect: (_) {},
                )
                .first
            as NPolygonOverlay;
    final p = polygon(true);
    expect(p.color.a, inExclusiveRange(0, 1));
    expect(polygon(false).color, Colors.transparent);
    final bounds = NLatLngBounds.from(p.coords);
    expect(bounds.containsPoint(const NLatLng(37.39, 126.92)), isTrue);
    expect(bounds.containsPoint(const NLatLng(37.56, 126.98)), isFalse);
    final point = gridPoint(const NLatLng(37.39, 126.92));
    expect(
      mapBounds(
        Rect.fromCenter(center: point, width: 10, height: 10),
      ).center.latitude,
      closeTo(37.39, .00001),
    );
  });
}
