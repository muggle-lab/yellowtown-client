import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_naver_map/flutter_naver_map.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'shared_reviews.dart';
import 'catalog.dart';
import 'example_map.dart';
import 'institution_badge.dart';
import 'institution_search.dart';
import 'institution_sheet.dart';
import 'public_map.dart';
import 'login_screen.dart';
import 'splash.dart';
import 'town_loading_indicator.dart';

const _mapClientId = 'yqx6240uk1';
final _mapAuthFailed = ValueNotifier(false);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    httpClient: LoadingHttpClient(),
    url: reviewApi,
    publishableKey: reviewPublishableKey,
  );
  await FlutterNaverMap().init(
    clientId: _mapClientId,
    onAuthFailed: (_) {
      _mapAuthFailed.value = true;
    },
  );
  final publicMap = await PublicMapData.load(rootBundle);
  runApp(YellowTown(publicMap: publicMap, useNaverMap: true));
}

class YellowTown extends StatelessWidget {
  YellowTown({
    super.key,
    ReviewStore? store,
    this.publicMap,
    this.useNaverMap = false,
  }) : store = store ?? DeviceReviewStore();

  final ReviewStore store;
  final PublicMapData? publicMap;
  final bool useNaverMap;

  ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final surface = dark ? const Color(0xff181d25) : Colors.white;
    final ink = Color(dark ? 0xfff0f3f7 : 0xff232e3d);
    final muted = Color(dark ? 0xffaeb9c8 : 0xff596577);
    final input = Color(dark ? 0xff242c37 : 0xfff2f4f6);
    final outline = Color(dark ? 0xff394453 : 0xffdce1e7);
    return ThemeData(
      fontFamily: 'WantedSans',
      bottomSheetTheme: BottomSheetThemeData(
        modalBackgroundColor: surface,
        dragHandleColor: dark
            ? const Color(0xff737984)
            : const Color(0xffaeb2b8),
      ),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff596577),
        brightness: brightness,
        surface: surface,
        onSurface: ink,
        onSurfaceVariant: muted,
        primary: ink,
        onPrimary: surface,
        surfaceContainerLow: input,
        surfaceContainer: input,
        surfaceContainerHigh: input,
        surfaceContainerHighest: input,
        outlineVariant: outline,
      ),
      scaffoldBackgroundColor: surface,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: brandYellow,
          foregroundColor: onBrandYellow,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: const TextStyle(
            fontFamily: 'WantedSans',
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    builder: buildLoadingOverlay,
    title: '노란동네',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    home: StartupSplash(
      child: MapHome(
        store: store,
        publicMap: publicMap,
        useNaverMap: useNaverMap,
      ),
    ),
  );
}

class MapHome extends StatefulWidget {
  const MapHome({
    super.key,
    required this.store,
    this.publicMap,
    required this.useNaverMap,
  });

  final ReviewStore store;
  final PublicMapData? publicMap;
  final bool useNaverMap;

  @override
  State<MapHome> createState() => _MapHomeState();
}

class _MapHomeState extends State<MapHome> {
  VoidCallback? _finishMapLoad;

  void _onMapAuthChanged() {
    if (_mapAuthFailed.value) _finishMapLoad?.call();
  }

  NaverMapController? _naver;
  final _camera = TransformationController();
  InstitutionType? _filter;
  String? _selectedInstitution;

  Set<String>? _areaIds;
  PublicMapData? _areaData;
  bool _searching = false;
  bool _areaChanged = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    if (widget.useNaverMap &&
        widget.publicMap != null &&
        !_mapAuthFailed.value) {
      _finishMapLoad = beginLoading();
      _mapAuthFailed.addListener(_onMapAuthChanged);
    }
    _camera.addListener(_onMapMoved);
  }

  Future<void> _addMarkers(
    NaverMapController controller,
    PublicMapData publicMap,
  ) async {
    final markers = <NMarker>{};
    for (final item in publicMap.institutions) {
      final position = publicMap.coordinates[item.id];
      if (position == null) continue;
      final marker = NMarker(
        id: item.id,
        position: position,
        icon: const NOverlayImage.fromAssetImage(
          'assets/kindergarten-marker.png',
        ),
        size: const Size(36, 39.6),
        anchor: const NPoint(0.5, 0.97),
        caption: NOverlayCaption(text: item.name),
      );
      marker.setOnTapListener((_) => _open(item));
      markers.add(marker);
    }
    if (markers.isNotEmpty) await controller.addOverlayAll(markers);
  }

  void _onMapMoved() {
    _revision++;
    if (!_areaChanged) setState(() => _areaChanged = true);
  }

  Future<void> _searchArea(
    Size size,
    Offset origin,
    double sx,
    double sy,
  ) async {
    final revision = _revision;
    final controller = _naver;
    final ids = <String>{};
    final data = widget.publicMap;
    if (data != null) {
      if (_searching) return;
      setState(() => _searching = true);
      try {
        NLatLng sceneLocation(Offset screen) {
          final point = _camera.toScene(screen) - origin;
          return data.locationFor(Offset(point.dx / sx, point.dy / sy));
        }

        final bounds = controller != null
            ? await controller.getContentBounds()
            : NLatLngBounds(
                southWest: sceneLocation(Offset(0, size.height)),
                northEast: sceneLocation(Offset(size.width, 0)),
              );
        final rows = await Supabase.instance.client
            .from('kindergartens')
            .select('disclosure')
            .gte('latitude', bounds.southLatitude)
            .lte('latitude', bounds.northLatitude)
            .gte('longitude', bounds.westLongitude)
            .lte('longitude', bounds.eastLongitude);
        if (!mounted || revision != _revision || controller != _naver) return;
        final result = data.withRecords([
          for (final row in rows) row['disclosure'] as Map<String, dynamic>,
        ]);
        if (controller != null) {
          await controller.clearOverlays(type: NOverlayType.marker);
          await _addMarkers(controller, result);
        }
        if (!mounted) return;
        setState(() {
          _areaData = result;
          _areaChanged = revision != _revision;
        });
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('기관을 조회하지 못했어요. 다시 시도해 주세요.')),
          );
        }
      } finally {
        if (mounted) setState(() => _searching = false);
      }
      return;
    } else {
      final viewport = Rect.fromPoints(
        _camera.toScene(Offset.zero),
        _camera.toScene(size.bottomRight(Offset.zero)),
      );
      for (final item in institutions) {
        final point = item.position;
        if (point != null &&
            viewport.contains(origin + Offset(point.dx * sx, point.dy * sy))) {
          ids.add(item.id);
        }
      }
    }
    setState(() {
      _areaIds = ids;
      _areaChanged = false;
    });
  }

  @override
  void dispose() {
    _mapAuthFailed.removeListener(_onMapAuthChanged);
    _finishMapLoad?.call();
    _camera.dispose();
    super.dispose();
  }

  void _open(Institution institution) {
    setState(() {
      _selectedInstitution = institution.id;
    });
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => InstitutionSheet(
        institution: institution,
        store: widget.store,
        catalog: (_areaData ?? widget.publicMap)?.institutions ?? institutions,
      ),
    ).then((showLocation) async {
      if (!mounted) return;
      setState(() => _selectedInstitution = null);
      final target =
          (_areaData ?? widget.publicMap)?.coordinates[institution.id];
      if (showLocation == true && target != null) {
        await _naver?.updateCamera(
          NCameraUpdate.scrollAndZoomTo(target: target),
        );
      }
    });
  }

  Future<void> _openSearch(List<Institution> candidates, String region) async {
    final institution = await Navigator.of(context).push<Institution>(
      MaterialPageRoute(
        builder: (context) =>
            InstitutionSearch(institutions: candidates, region: region),
      ),
    );
    if (!mounted || institution == null) return;
    final target = (_areaData ?? widget.publicMap)?.coordinates[institution.id];
    if (target != null) {
      await _naver?.updateCamera(NCameraUpdate.scrollAndZoomTo(target: target));
      if (!mounted) return;
    }
    _open(institution);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final publicMap = widget.publicMap;
    final isPublic = publicMap != null;
    final region = isPublic ? '안양시 만안구' : '안양시 만안구 안양6동 안양천서로 177';
    final visible =
        (_areaData?.institutions ?? publicMap?.institutions ?? institutions)
            .where(
              (institution) => _filter == null || institution.type == _filter,
            )
            .toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(
          builder: (context, bounds) {
            final origin = isPublic
                ? Offset(11, bounds.maxHeight * .07)
                : Offset.zero;
            final sx = (bounds.maxWidth - origin.dx * 2) / mapWidth;
            final sy = (bounds.maxHeight - origin.dy) / mapHeight;
            final markerWidth = isPublic ? 44.0 : 124.0;
            return Stack(
              fit: StackFit.expand,
              children: [
                if (publicMap != null && widget.useNaverMap)
                  ValueListenableBuilder<bool>(
                    valueListenable: _mapAuthFailed,
                    builder: (context, failed, _) => failed
                        ? const Center(child: Text('네이버 지도 인증을 확인해 주세요.'))
                        : NaverMap(
                            options: const NaverMapViewOptions(
                              initialCameraPosition: NCameraPosition(
                                target: PublicMapData.center,
                                zoom: 14,
                              ),
                              contentPadding: EdgeInsets.only(
                                top: 90,
                                bottom: 110,
                              ),
                            ),
                            onCameraChange: (reason, _) {
                              if (reason == NCameraUpdateReason.gesture ||
                                  reason == NCameraUpdateReason.control) {
                                _onMapMoved();
                              }
                            },
                            onMapLoaded: _finishMapLoad,
                            onMapReady: (controller) {
                              _naver = controller;
                              _addMarkers(controller, publicMap);
                            },
                          ),
                  )
                else
                  InteractiveViewer(
                    key: const Key('example-map'),
                    transformationController: _camera,
                    minScale: 1,
                    maxScale: 3.5,
                    boundaryMargin: const EdgeInsets.all(85),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          painter: publicMap == null
                              ? _ScaledMap(dark, sx, sy)
                              : PublicMapPainter(
                                  publicMap,
                                  dark,
                                  sx,
                                  sy,
                                  origin,
                                ),
                        ),
                        for (final institution in visible)
                          if (institution.position != null &&
                              (_areaIds?.contains(institution.id) ?? true))
                            Positioned(
                              left:
                                  origin.dx +
                                  institution.position!.dx * sx -
                                  markerWidth / 2,
                              top:
                                  origin.dy +
                                  institution.position!.dy * sy -
                                  (isPublic ? 22 : 20),
                              width: markerWidth,
                              child: _Marker(
                                institution: institution,
                                selected:
                                    _selectedInstitution == institution.id,
                                onTap: () => _open(institution),
                              ),
                            ),
                      ],
                    ),
                  ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    minimum: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Material(
                                  color: colors.surface,
                                  elevation: 5,
                                  shadowColor: Colors.black38,
                                  borderRadius: BorderRadius.circular(16),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    key: const Key('open-institution-search'),
                                    onTap: () => _openSearch(visible, region),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 15,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.search_rounded,
                                            size: 22,
                                            color: colors.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              '기관 이름이나 주소 검색',
                                              style: theme.textTheme.bodyLarge
                                                  ?.copyWith(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const _ProfileButton(),
                            ],
                          ),
                          const SizedBox(height: 5),
                          if (_areaChanged)
                            Center(
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  backgroundColor: colors.surface,
                                  foregroundColor: colors.onSurface,
                                  textStyle: theme
                                      .filledButtonTheme
                                      .style
                                      ?.textStyle
                                      ?.resolve({})
                                      ?.copyWith(fontSize: 14),
                                  elevation: 5,
                                  shadowColor: Colors.black38,
                                  shape: const StadiumBorder(),
                                  padding: const EdgeInsets.only(
                                    left: 8,
                                    right: 12,
                                  ),
                                ),
                                onPressed: _searching
                                    ? null
                                    : () => _searchArea(
                                        bounds.biggest,
                                        origin,
                                        sx,
                                        sy,
                                      ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.refresh_rounded, size: 18),
                                    SizedBox(width: 5),
                                    Text('현 지도에서 검색'),
                                  ],
                                ),
                              ),
                            ),
                          if (!isPublic)
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final type in [
                                  null,
                                  ...InstitutionType.values,
                                ])
                                  ChoiceChip(
                                    label: Text(type?.label ?? '전체'),
                                    selected: _filter == type,
                                    showCheckmark: false,
                                    backgroundColor: colors.surface,
                                    selectedColor: brandYellow,
                                    elevation: 3,
                                    shadowColor: Colors.black38,
                                    selectedShadowColor: Colors.black38,
                                    labelStyle: TextStyle(
                                      color: _filter == type
                                          ? onBrandYellow
                                          : colors.onSurface,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    shape: const StadiumBorder(),
                                    side: BorderSide.none,
                                    onSelected: (_) =>
                                        setState(() => _filter = type),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    top: false,
                    minimum: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        FloatingActionButton.small(
                          tooltip: isPublic
                              ? '안양천서로 177 기준 위치로 이동'
                              : '안양천서로 177 예시 위치로 이동',
                          backgroundColor: colors.surface,
                          foregroundColor: colors.onSurface,
                          shape: const CircleBorder(),
                          onPressed: () {
                            if (isPublic && widget.useNaverMap) {
                              _naver?.updateCamera(
                                NCameraUpdate.scrollAndZoomTo(
                                  target: PublicMapData.center,
                                  zoom: 14,
                                ),
                              );
                              return;
                            }
                            _camera.value = publicMap == null
                                ? Matrix4.identity()
                                : Matrix4.translationValues(
                                    bounds.maxWidth / 2 -
                                        origin.dx -
                                        publicMap.anchor.dx * sx,
                                    bounds.maxHeight / 2 -
                                        origin.dy -
                                        publicMap.anchor.dy * sy,
                                    0,
                                  );
                          },
                          child: const Icon(Icons.my_location_rounded),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.surface.withValues(
                                      alpha: .95,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      isPublic
                                          ? widget.useNaverMap
                                                ? '만안구 유치원 · 공공데이터 지도'
                                                : '만안구 유치원 · 공공데이터 지도\n© OpenStreetMap contributors · ODbL'
                                          : '안양6동 · 예시 지도',
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ScaledMap extends CustomPainter {
  const _ScaledMap(this.dark, this.sx, this.sy);

  final bool dark;
  final double sx;
  final double sy;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(sx, sy);
    ExampleMap(dark).paint(canvas, const Size(mapWidth, mapHeight));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScaledMap oldDelegate) =>
      dark != oldDelegate.dark || sx != oldDelegate.sx || sy != oldDelegate.sy;
}

class _Marker extends StatelessWidget {
  const _Marker({
    required this.institution,
    required this.onTap,
    required this.selected,
  });

  final Institution institution;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    if (!institution.isExample) {
      return Tooltip(
        message: institution.name,
        child: Semantics(
          button: true,
          child: GestureDetector(
            key: ValueKey('marker-${institution.id}'),
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: SizedBox.square(
              dimension: 44,
              child: Center(
                child: InstitutionBadge(
                  institution.type,
                  size: selected ? 40 : 30,
                  pin: true,
                ),
              ),
            ),
          ),
        ),
      );
    }
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      child: GestureDetector(
        key: ValueKey('marker-${institution.id}'),
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: [
            InstitutionBadge(
              institution.type,
              size: selected ? 38 : 32,
              pin: true,
            ),
            const SizedBox(height: 3),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: .93),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(
                  institution.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton();

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    final colors = Theme.of(context).colorScheme;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = auth.currentUser;
        final metadata = user?.userMetadata;
        final raw = metadata?['avatar_url'] ?? metadata?['picture'];
        final uri = raw is String ? Uri.tryParse(raw) : null;
        final placeholder = Icon(
          Icons.person_outline_rounded,
          color: colors.onSurfaceVariant,
        );
        return Material(
          color: colors.surface,
          elevation: 5,
          shadowColor: Colors.black38,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: IconButton(
            tooltip: user == null ? '로그인' : '내 프로필',
            constraints: const BoxConstraints.tightFor(width: 52, height: 52),
            padding: const EdgeInsets.all(5),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
            ),
            icon: uri != null && uri.isScheme('https') && uri.host.isNotEmpty
                ? ClipOval(
                    child: Image.network(
                      uri.toString(),
                      width: 42,
                      height: 42,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      errorBuilder: (_, error, stack) => placeholder,
                    ),
                  )
                : placeholder,
          ),
        );
      },
    );
  }
}
