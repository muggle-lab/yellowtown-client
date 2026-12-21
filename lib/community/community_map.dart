import '../school_markers.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import '../catalog.dart';
import '../map_auth.dart';
import 'community_boundaries.dart';
import 'community_widgets.dart';

/// 커뮤니티 지도 공개 시 --dart-define=SHOW_COMMUNITY_MAP=true 로 빌드한다.
const showCommunityMap = bool.fromEnvironment('SHOW_COMMUNITY_MAP');

class CommunityMapButton extends StatelessWidget {
  const CommunityMapButton({super.key, this.communityId});
  final String? communityId;
  @override
  Widget build(BuildContext context) => ElevatedButton.icon(
    style: ElevatedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: const Color(0xff232e3d),
      surfaceTintColor: Colors.transparent,
      elevation: 5,
      shadowColor: Colors.black38,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: const BorderSide(color: Color(0xffe0e5eb)),
    ),
    onPressed: () => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => _MapScreen(communityId))),
    icon: const Icon(Icons.map_outlined, color: slateBlue),
    label: const Text(
      '전체 지도 보기',
      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    ),
  );
}

Path _path(List lines, {required bool close}) {
  final result = Path()..fillType = PathFillType.evenOdd;
  for (final List line in lines) {
    result.moveTo(line[0].toDouble(), line[1].toDouble());
    for (int i = 2; i < line.length; i += 2) {
      result.lineTo(line[i].toDouble(), line[i + 1].toDouble());
    }
    if (close) result.close();
  }
  return result;
}

class _Region {
  _Region(Map row)
    : boundaries = CommunityBoundaries(row),
      shape = _path(
        (row['polygons'] as List).expand((p) => p as List).toList(),
        close: true,
      ),
      borders = _path(row['borders'], close: false);
  final CommunityBoundaries boundaries;
  final Path shape, borders;
  late final Rect bounds = shape.getBounds();
  late final List<ui.PathMetric> edges = borders.computeMetrics().toList();
  late final Color color;
}

Future<Map<String, _Region>> _load(AssetBundle bundle) async {
  final Map raw = jsonDecode(
    await bundle.loadString('assets/community_map.json'),
  );
  final regions = <String, _Region>{};
  const palette = [
    Color(0xff93cec0),
    Color(0xffcbbce6),
    Color(0xffaccce6),
    Color(0xfff1b99e),
    Color(0xffbcd59f),
    Color(0xffecaec5),
    Color(0xff85c5d2),
  ];
  for (final String id in raw.keys) {
    final r = _Region(raw[id]);
    final adjacent = {
      for (final other in regions.values)
        if (other.bounds.overlaps(r.bounds.inflate(5))) other.color,
    };
    r.color = palette.firstWhere(
      (c) => !adjacent.contains(c),
      orElse: () => palette[regions.length % palette.length],
    );
    regions[id] = r;
  }
  return regions;
}

class _MapScreen extends StatefulWidget {
  const _MapScreen(this.id);
  final String? id;
  @override
  State<_MapScreen> createState() => _MapState();
}

class _MapState extends State<_MapScreen> {
  late final Future<Map<String, _Region>> future = _load(
    DefaultAssetBundle.of(context),
  );
  late String? selected = widget.id;
  Offset? center;
  double? scale;
  late Offset anchor;
  late double startScale;

  NaverMapController? controller;
  // Reuse the two backgrounds for all 230 native labels.
  late final Future<List<NOverlayImage>> badges = Future.wait([
    for (final active in [false, true])
      NOverlayImage.fromWidget(
        context: context,
        size: const Size(60, 28),
        widget: DecoratedBox(
          decoration: ShapeDecoration(
            color: active ? brandYellow : Colors.white,
            shape: const StadiumBorder(),
          ),
        ),
      ),
  ]);
  bool failed = false;
  bool drawing = false;
  bool dirty = false;
  final shown =
      <String, ({bool selected, bool coarse, List<NOverlayInfo> items})>{};
  late Map<String, _Region> areas;
  late final Rect country = areas.values
      .map((r) => r.bounds)
      .reduce((a, b) => a.expandToInclude(b));

  void focus(String? id) {
    if (!mounted) return;
    setState(() {
      selected = id;
      center = null;
      scale = null;
    });
    if (naverMapAvailable.value && controller != null) moveToSelection();
  }

  void fallback(Object error) {
    if (!mounted) return;
    debugPrint('동네 지도 오류: $error');
    setState(() {
      failed = true;
      controller = null;
    });
  }

  Future<void> moveToSelection() async {
    final map = controller;
    if (map == null) return;
    try {
      final area = areas[selected]?.bounds;
      final target = area == null
          ? country
          : area.inflate(area.longestSide * .48);
      await map.updateCamera(
        NCameraUpdate.fitBounds(
          mapBounds(target),
          padding: const EdgeInsets.all(22),
        )..setAnimation(duration: const Duration(milliseconds: 300)),
      );
      if (mounted) refresh();
    } catch (e) {
      fallback(e);
    }
  }

  // The SDK may deliver another idle event while overlays are being sent.
  // Serialize changes, always finishing with the most recent viewport.
  Future<void> refresh() async {
    final map = controller;
    if (!mounted || map == null) return;
    dirty = true;
    if (drawing) return;
    drawing = true;
    try {
      while (dirty && mounted && controller == map) {
        dirty = false;
        final backgrounds = await badges;
        if (!mounted || controller != map) return;
        final bounds = await map.getContentBounds();
        if (!mounted || controller != map) return;
        final view = Rect.fromPoints(
          gridPoint(bounds.northWest),
          gridPoint(bounds.southEast),
        );
        final window = view.inflate(view.longestSide * .15);
        final coarse = view.longestSide > 8800;
        final active = selected;
        final visible = {
          for (final e in areas.entries)
            if (window.overlaps(e.value.bounds)) e.key,
        };
        final remove = shown.keys
            .where(
              (id) =>
                  !visible.contains(id) ||
                  shown[id]!.selected != (id == active) ||
                  shown[id]!.coarse != coarse,
            )
            .toList();
        if (remove.length > 40) {
          await map.clearOverlays();
          shown.clear();
          schoolOverlays.clear();
        } else {
          await Future.wait([
            for (final id in remove)
              for (final info in shown.remove(id)!.items)
                map.deleteOverlay(info),
          ]);
        }
        if (!mounted || controller != map) return;
        final additions = <NAddableOverlay>{};
        for (final id in visible.difference(shown.keys.toSet())) {
          final items = areas[id]!.boundaries
              .overlays(
                id,
                selected: id == active,
                coarse: coarse,
                fill: areas[id]!.color,
                onSelect: focus,
              )
              .toList();
          items.add(
            areas[id]!.boundaries.marker(
              id,
              selected: id == active,
              background: backgrounds[id == active ? 1 : 0],
              onSelect: focus,
            ),
          );
          shown[id] = (
            selected: id == active,
            coarse: coarse,
            items: [for (final item in items) item.info],
          );
          additions.addAll(items);
        }
        if (additions.isNotEmpty) await map.addOverlayAll(additions);
        await refreshSchools(map, bounds);
      }
    } catch (e) {
      fallback(e);
    } finally {
      drawing = false;
    }
  }

  final _clusters = SchoolClusterSelection();
  final schoolOverlays = <NOverlayInfo>[];
  Future<void> refreshSchools(
    NaverMapController map,
    NLatLngBounds bounds,
  ) async {
    bool current() => mounted && controller == map && !dirty;
    try {
      final rows = await schoolRows(bounds, summary: true, current: current);
      if (rows == null || !current()) return;
      final camera = await map.getCameraPosition();
      await Future.wait(schoolOverlays.map(map.deleteOverlay));
      schoolOverlays.clear();
      if (!current() || rows.isEmpty) return;
      final markers = _clusters.forMap(
        map,
        summaryMarkers(rows, (code, point) {
          final p = gridPoint(point);
          for (final e in areas.entries) {
            if (e.value.bounds.contains(p) && e.value.shape.contains(p)) {
              focus(e.key);
              break;
            }
          }
        }),
        camera.zoom,
        const EdgeInsets.all(64),
      );
      schoolOverlays.addAll(markers.map((m) => m.info));
      await map.addOverlayAll(markers);
    } catch (error) {
      debugPrint('유치원 지도 조회 오류: $error');
    }
  }

  Widget nativeMap() => NaverMap(
    options: NaverMapViewOptions(
      initialCameraPosition: NCameraPosition(
        target: mapBounds(areas[widget.id]?.bounds ?? country).center,
        zoom: areas.containsKey(widget.id) ? 10 : 6,
      ),
      consumeSymbolTapEvents: false,
      scaleBarEnable: false,
      logoAlign: NLogoAlign.leftBottom,
      logoMargin: EdgeInsets.only(
        left: 12,
        bottom: math.max(12, MediaQuery.viewPaddingOf(context).bottom),
      ),
    ),
    onMapReady: (map) {
      controller = map;
      schoolOverlays.clear();
      shown.clear();
      moveToSelection();
    },
    onCameraIdle: refresh,
    onMapTapped: (_, point) {
      final p = gridPoint(point);
      for (final e in areas.entries) {
        if (e.value.bounds.contains(p) && e.value.shape.contains(p)) {
          focus(e.key);
          break;
        }
      }
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Tooltip(
        message: "지도 출처",
        child: InkWell(
          onTap: () => showAboutDialog(
            context: context,
            applicationName: '지도 출처',
            children: const [
              SelectableText(
                '통계청 SGIS (공공누리 제1유형)\nvuski/admdongkor 2026.10.01\nhttps://github.com/vuski/admdongkor\nCC BY 4.0 https://creativecommons.org/licenses/by/4.0/\n시군구 경계 병합·투영·단순화',
              ),
            ],
          ),
          child: const Text(
            '동네 이야기 지도',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
          ),
        ),
      ),
    ),
    body: SafeArea(
      bottom: false,
      child: FutureBuilder<Map<String, _Region>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('지도를 불러오지 못했어요.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final regions = snapshot.requireData;
          areas = regions;
          final current = regions[selected];
          return ValueListenableBuilder<bool>(
            valueListenable: naverMapAvailable,
            builder: (context, available, _) {
              if (available && !failed) return nativeMap();
              return LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  final mid = size.center(Offset.zero);
                  final target = current?.bounds ?? country;
                  double fit(Rect r) =>
                      .79 *
                      math.min(size.width / r.width, size.height / r.height);
                  final origin = center ?? target.center;
                  final zoom = scale ?? fit(target);
                  Offset world(Offset p) => origin + (p - mid) / zoom;
                  void update(double value, Offset fixed, Offset point) {
                    final next = value.clamp(fit(country) * .8, 8.0);
                    final c = fixed - (point - mid) / next;
                    setState(() {
                      scale = next;
                      center = Offset(
                        c.dx.clamp(country.left, country.right),
                        c.dy.clamp(country.top, country.bottom),
                      );
                    });
                  }

                  return GestureDetector(
                    key: const Key('community-map-canvas'),
                    onTapUp: (e) {
                      final p = world(e.localPosition);
                      for (final entry in regions.entries) {
                        if (entry.value.bounds.contains(p) &&
                            entry.value.shape.contains(p)) {
                          focus(entry.key);
                          return;
                        }
                      }
                    },
                    onScaleStart: (e) {
                      anchor = world(e.localFocalPoint);
                      startScale = zoom;
                    },
                    onScaleUpdate: (e) =>
                        update(startScale * e.scale, anchor, e.localFocalPoint),
                    child: ClipRect(
                      child: CustomPaint(
                        size: size,
                        painter: _MapPainter(
                          regions.values,
                          current,
                          origin,
                          zoom,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    ),
  );
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.regions, this.selected, this.center, this.zoom);
  final Iterable<_Region> regions;
  final _Region? selected;
  final Offset center;
  final double zoom;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xffe9f3f6), BlendMode.src);
    final mid = size.center(Offset.zero);
    final viewport = Rect.fromCenter(
      center: center,
      width: size.width / zoom,
      height: size.height / zoom,
    );
    final visible = regions
        .where((r) => viewport.overlaps(r.bounds) && r != selected)
        .toList();
    final fill = Paint();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / zoom
      ..color = Colors.white;
    canvas.save();
    canvas.translate(mid.dx, mid.dy);
    canvas.scale(zoom);
    canvas.translate(-center.dx, -center.dy);
    for (final r in visible) {
      canvas.drawPath(r.shape, fill..color = r.color);
      canvas.drawPath(r.shape, stroke);
    }
    final active = selected;
    if (active != null && viewport.overlaps(active.bounds)) {
      canvas.drawPath(active.shape, fill..color = brandYellow);
      canvas.drawPath(
        active.shape,
        stroke
          ..color = const Color(0xff916d13)
          ..strokeWidth = 1.5 / zoom,
      );
      stroke.strokeWidth = 1 / zoom;
      for (final edge in active.edges) {
        for (double i = 0; i < edge.length; i += 7 / zoom) {
          canvas.drawPath(edge.extractPath(i, i + 4 / zoom), stroke);
        }
      }
    }
    canvas.restore();
    final occupied = <Rect>[];
    for (final r in [if (active != null) active, ...visible]) {
      final p = mid + (r.boundaries.center - center) * zoom;
      if (!(Offset.zero & size).contains(p)) continue;
      final text = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: r.boundaries.title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Color(0xff232e3d),
          ),
        ),
      )..layout();
      final box = Rect.fromCenter(
        center: p,
        width: text.width + 18,
        height: r == active ? 30 : 26,
      );
      if (!occupied.any(box.overlaps)) {
        occupied.add(box.inflate(3));
        final pill = RRect.fromRectAndRadius(box, const Radius.circular(15));
        canvas.drawRRect(
          pill,
          fill..color = r == active ? brandYellow : Colors.white,
        );
        text.paint(canvas, p - text.size.center(Offset.zero));
      }
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.center != center || old.zoom != zoom || old.selected != selected;
}
