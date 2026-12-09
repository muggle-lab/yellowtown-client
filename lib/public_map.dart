import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:flutter_naver_map/flutter_naver_map.dart';

import 'catalog.dart';
import 'example_map.dart';

class PublicMapData {
  PublicMapData._(
    this.anchor,
    this.layers,
    this.institutions,
    this.coordinates,
    this.geoBounds,
  );

  static const recordColumns =
      'disclosure,recruitments:kindergarten_recruitments(starts_on,ends_on,notice_url)';

  static Map<String, dynamic> disclosureFromRow(Map<String, dynamic> row) => {
    ...row['disclosure'] as Map<String, dynamic>,
    'recruitments': row['recruitments'],
  };

  static const center = NLatLng(37.393959493, 126.9364993987);
  final Map<String, NLatLng> coordinates;
  final Rect geoBounds;
  NLatLng locationFor(Offset point) => NLatLng(
    geoBounds.bottom - point.dy / mapHeight * geoBounds.height,
    geoBounds.left + point.dx / mapWidth * geoBounds.width,
  );

  final Offset anchor;
  final Map<String, List<Path>> layers;
  final List<Institution> institutions;

  static Future<PublicMapData> load(
    AssetBundle bundle, {
    bool includeCatalog = true,
  }) async {
    final files = await Future.wait([
      bundle.loadString('assets/anyang_osm.json'),
      if (includeCatalog) bundle.loadString('assets/anyang_institutions.json'),
    ]);
    final geometry = jsonDecode(files[0]) as Map<String, dynamic>;
    final bounds = (geometry['bounds'] as List).cast<num>();
    final [west, south, east, north] = bounds;

    Offset project(num lon, num lat) => Offset(
      (lon - west) / (east - west) * mapWidth,
      (north - lat) / (north - south) * mapHeight,
    );

    final layers = <String, List<Path>>{};
    for (final entry in (geometry['layers'] as Map<String, dynamic>).entries) {
      layers[entry.key] = [
        for (final line in entry.value as List)
          Path()..addPolygon([
            for (var i = 0; i < (line as List).length; i += 2)
              project(line[i] as num, line[i + 1] as num),
          ], entry.key == 'green' || entry.key == 'water'),
      ];
    }

    final map = PublicMapData._(
      project(center.longitude, center.latitude),
      layers,
      [],
      {},
      Rect.fromLTRB(
        west.toDouble(),
        south.toDouble(),
        east.toDouble(),
        north.toDouble(),
      ),
    );
    return includeCatalog
        ? map.withRecords(
            (jsonDecode(files[1]) as List).cast<Map<String, dynamic>>(),
          )
        : map;
  }

  PublicMapData withRecords(List<Map<String, dynamic>> records) {
    final institutions = [
      for (final record in records)
        Institution.publicRecord(
          name: record['name'] as String,
          code: record['kindercode'] as String,
          hours: record['hours'] as String,
          timing: record['timing'] as String,
          address: record['address'] as String,
          position: record['longitude'] == null || record['latitude'] == null
              ? null
              : Offset(
                  ((record['longitude'] as num) - geoBounds.left) /
                      geoBounds.width *
                      mapWidth,
                  (geoBounds.bottom - (record['latitude'] as num)) /
                      geoBounds.height *
                      mapHeight,
                ),
          operator: record['operator'] as String,
          disclosure: record,
        ),
    ];
    // Anyang City's welfare directory lists the complex at this address in Anyang 7-dong.
    return PublicMapData._(anchor, layers, institutions, {
      for (final (i, row) in records.indexed)
        if (row['latitude'] is num && row['longitude'] is num)
          institutions[i].id: NLatLng(
            (row['latitude'] as num).toDouble(),
            (row['longitude'] as num).toDouble(),
          ),
    }, geoBounds);
  }
}

class PublicMapPainter extends CustomPainter {
  const PublicMapPainter(this.data, this.dark, this.sx, this.sy, this.origin);

  final PublicMapData data;
  final bool dark;
  final double sx;
  final double sy;
  final Offset origin;

  static const _land = (Color(0xffe9e8de), Color(0xff22292d));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawColor(dark ? _land.$2 : _land.$1, BlendMode.srcOver);
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(sx, sy);

    void draw(String layer, Color light, Color darkColor, [double? width]) {
      final paint = Paint()..color = dark ? darkColor : light;
      if (width != null) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
      }
      for (final path in data.layers[layer] ?? const <Path>[]) {
        canvas.drawPath(path, paint);
      }
    }

    draw('green', const Color(0xffc6dba8), const Color(0xff2b453b));
    draw('water', const Color(0xffa4d4df), const Color(0xff35555d));
    draw('river', const Color(0xffa4d4df), const Color(0xff35555d), 8);
    draw('local', const Color(0xfffbf8f1), const Color(0xff343e42), 2.2);
    draw('main', const Color(0xffd6c7af), const Color(0xff1e2427), 6);
    draw('main', const Color(0xfffcf1d5), const Color(0xff4a555b), 4);
    canvas.restore();

    final anchor = origin + Offset(data.anchor.dx * sx, data.anchor.dy * sy);
    canvas.drawCircle(anchor, 8, Paint()..color = Colors.white);
    canvas.drawCircle(anchor, 6, Paint()..color = const Color(0xff258aef));
  }

  @override
  bool shouldRepaint(PublicMapPainter oldDelegate) =>
      data != oldDelegate.data ||
      dark != oldDelegate.dark ||
      sx != oldDelegate.sx ||
      sy != oldDelegate.sy ||
      origin != oldDelegate.origin;
}
