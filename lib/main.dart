import 'community/community_push.dart';
import 'app_env.dart';
import 'app_sheet.dart';
import 'dart:async';
import 'dart:math' as math;
import 'recruitment_dates.dart';

import 'admission_notice.dart';
import 'community/inbox.dart';
import 'profile_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_naver_map/flutter_naver_map.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'catalog.dart';
import 'community/neighborhood_stories.dart';
import 'community/neighborhood_verification.dart';
import 'community/stories_entry_card.dart';
import 'example_map.dart';
import 'institution_badge.dart';
import 'institution_search.dart';
import 'institution_sheet.dart';
import 'public_map.dart';
import 'map_auth.dart';
import 'login_screen.dart';
import 'location_permission_screen.dart';
import 'notification_permission_screen.dart';
import 'profile_screen.dart';
import 'splash.dart';
import 'town_loading_indicator.dart';

// Display size of the logo in flutter_naver_map 1.4.4.
const _naverLogoSize = Size(48, 17);
const _mapClientId = 'yqx6240uk1';
final _mapAuthFailed = ValueNotifier(false);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  checkAppEnv();
  await Supabase.initialize(
    httpClient: LoadingHttpClient(),
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );
  await FlutterNaverMap().init(
    clientId: _mapClientId,
    onAuthFailed: (error) {
      debugPrint('Naver Map auth failed: $error');
      _mapAuthFailed.value = true;
      naverMapAvailable.value = false;
    },
  );
  naverMapAvailable.value = !_mapAuthFailed.value;
  final publicMap = await PublicMapData.load(rootBundle, includeCatalog: false);
  final app = YellowTown(publicMap: publicMap, useNaverMap: true);
  // dev 빌드가 스토어에 섞이지 않도록 화면 모서리에 표시한다.
  runApp(
    isProd
        ? app
        : Banner(
            message: 'DEV',
            location: BannerLocation.topStart,
            textDirection: TextDirection.ltr,
            layoutDirection: TextDirection.ltr,
            child: app,
          ),
  );
  unawaited(
    communityPush.start(openPushPost, () async {
      await communityPush.navigator.currentState?.push<void>(
        MaterialPageRoute(
          builder: (_) => NeighborhoodStoriesScreen(services: app.community),
        ),
      );
    }),
  );
}

class YellowTown extends StatelessWidget {
  YellowTown({
    super.key,
    ReviewStore? store,
    this.publicMap,
    this.useNaverMap = false,
    CommunityServices? community,
  }) : store = store ?? DeviceReviewStore(),
       community = community ?? CommunityServices();

  final ReviewStore store;
  final CommunityServices community;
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
    navigatorKey: communityPush.navigator,
    scaffoldMessengerKey: communityPush.messenger,
    builder: (_, navigator) => StartupSplash(child: navigator!),
    title: '노란동네',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    themeMode: ThemeMode.light,
    home: MapHome(
      store: store,
      publicMap: publicMap,
      useNaverMap: useNaverMap,
      community: community,
    ),
  );
}

class MapHome extends StatefulWidget {
  final PushOnboarding? pushOnboarding;

  const MapHome({
    super.key,
    required this.store,
    this.publicMap,
    required this.useNaverMap,
    required this.community,
    this.pushOnboarding,
  });

  final ReviewStore store;
  final CommunityServices community;
  final PublicMapData? publicMap;
  final bool useNaverMap;

  @override
  State<MapHome> createState() => _MapHomeState();
}

class _MapHomeState extends State<MapHome>
    with
        SingleTickerProviderStateMixin,
        WidgetsBindingObserver,
        SeoulDateObserver<MapHome> {
  NLocationOverlay? _locationOverlay;
  NOverlayImage? _locationIcon;
  late final AnimationController _pulse;

  void _animateLocation() {
    final progress = _pulse.value;
    _locationOverlay
      ?..setCircleRadius(9 + 23 * progress)
      ..setCircleColor(brandYellow.withValues(alpha: .4 * (1 - progress)));
  }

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
  Completer<void>? _areaRequest;
  bool get _searching => _areaRequest != null;
  bool _areaChanged = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..addListener(_animateLocation);
    if (widget.useNaverMap &&
        widget.publicMap != null &&
        !_mapAuthFailed.value) {
      _finishMapLoad = beginLoading();
      _mapAuthFailed.addListener(_onMapAuthChanged);
    }
    if (widget.useNaverMap) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resolveInitialTarget();
      });
    }
    _camera.addListener(_onMapMoved);
  }

  MaterialPageRoute<bool>? _permissionRoute;
  int _activation = 0;
  VoidCallback? _locateFromMap;

  Future<bool> _showPermissionScreen({bool initial = false}) async {
    final route = MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => LocationPermissionScreen(continueOnDenial: initial),
    );
    _permissionRoute = route;
    try {
      return await hideLoadingWhile<bool?>(
            () => Navigator.of(context).push(route),
          ) ??
          false;
    } finally {
      _permissionRoute = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (!widget.useNaverMap || state != AppLifecycleState.resumed) return;
    if (!_initialTargetResolved && _permissionRoute == null) return;
    unawaited(_checkPermissionOnResume(++_activation));
  }

  Future<void> _checkPermissionOnResume(int activation) async {
    final route = _permissionRoute;
    final granted = await _readPermission();
    if (!mounted ||
        route != _permissionRoute ||
        activation != _activation ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (route != null) {
      if (granted && route.isActive) {
        Navigator.of(context).removeRoute(route, true);
      }
      return;
    }
    if (granted || locationPermissionFlowActive(context)) return;
    if (await _showPermissionScreen() &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true) {
      _locateFromMap?.call();
    }
  }

  /// Where the map first opens. Resolved before the map is built so it
  /// starts at the user's location instead of loading 만안구 and then
  /// jumping; null (no permission or no fix in time) falls back to 만안구.
  NLatLng? _initialTarget;
  bool _initialTargetResolved = false;

  bool _initialPermissionGranted = false;

  // Never gate the first map frame on a system permission dialog callback.
  Future<bool> _readPermission() => widget.community
      .readLocationPermission()
      .timeout(const Duration(seconds: 3), onTimeout: () => false);

  Future<void> _showNotificationIntro() async {
    final push = widget.pushOnboarding ?? communityPush;
    try {
      final show = await push.shouldShowIntro().timeout(
        const Duration(seconds: 3),
        onTimeout: () => false,
      );
      if (!mounted || !show || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      await hideLoadingWhile(
        () => Navigator.of(context).push<bool>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => NotificationPermissionScreen(
              request: push.requestNotifications,
            ),
          ),
        ),
      );
      await push.finishIntro();
    } catch (_) {
      debugPrint('알림 권한 안내를 건너뜁니다.');
    }
  }

  Future<void> _resolveInitialTarget() async {
    try {
      var granted = await _readPermission();
      if (!mounted) return;
      if (!granted) {
        granted = await _showPermissionScreen(initial: true);
        if (!mounted) return;
      }
      await _showNotificationIntro();
      if (!mounted) return;
      _initialPermissionGranted = granted;
      if (granted && widget.publicMap != null && !_mapAuthFailed.value) {
        final tracker = NDefaultMyLocationTracker();
        _initialTarget = await tracker.getCurrentPositionOnce().timeout(
          const Duration(seconds: 5),
        );
      }
    } catch (_) {
      // Fall back to 만안구; _loadInitialArea retries the location later.
    }
    if (mounted) setState(() => _initialTargetResolved = true);
  }

  static const _markerAsset = 'assets/kindergarten-marker.png';
  static const _recruitingMarkerAsset =
      'assets/recruiting-kindergarten-marker.png';
  // Markers must use bundle assets. fromByteArray/fromWidget write a PNG into
  // flutter_naver_map's temp folder, and the plugin's first-use setup deletes
  // other folders there without awaiting, so two images saved at once can
  // lose their files. iOS then force-unwraps the missing image and the app
  // terminates (TestFlight build 8 crash in makeOverlayImageWithPath).
  // Bundle assets cannot disappear; test/asset_references_test.dart checks
  // that they are declared and present.
  static const _markerIcon = NOverlayImage.fromAssetImage(_markerAsset);
  static const _recruitingMarkerIcon = NOverlayImage.fromAssetImage(
    _recruitingMarkerAsset,
  );

  Future<void> _addMarkers(
    NaverMapController controller,
    PublicMapData publicMap,
  ) async {
    final markers = <NMarker>{};
    for (final item in publicMap.institutions) {
      final position = publicMap.coordinates[item.id];
      if (position == null) continue;
      final recruiting = item.showRecruitmentLabel;
      final marker = NMarker(
        id: item.id,
        position: position,
        icon: recruiting ? _recruitingMarkerIcon : _markerIcon,
        size: recruiting ? const Size(72, 64) : const Size(36, 39.6),
        anchor: NPoint(0.5, recruiting ? 0.9815 : 0.97),
        caption: NOverlayCaption(text: item.name),
      );
      marker.setOnTapListener((_) => _open(item));
      markers.add(marker);
    }
    if (markers.isNotEmpty) await controller.addOverlayAll(markers);
  }

  @override
  void onSeoulDateChanged() {
    super.onSeoulDateChanged();
    final controller = _naver;
    final data = _areaData;
    if (controller != null && data != null) _addMarkers(controller, data);
  }

  void _onMapMoved() {
    _revision++;
    if (!_areaChanged) setState(() => _areaChanged = true);
  }

  Timer? _mapLoadDeadline;
  bool _mapLoaded = false;
  bool _initialSearchStarted = false;

  Future<void> _loadInitialArea(
    Size size,
    Offset origin,
    double sx,
    double sy,
  ) async {
    final controller = _naver;
    if (controller == null || _initialSearchStarted) return;
    _initialSearchStarted = true;
    final revision = _revision;
    if (_initialTarget case final position?) {
      // The camera already opened here; just mark it and search around it.
      await _showLocation(controller, position);
      if (mounted && controller == _naver && revision == _revision) {
        await _searchArea(size, origin, sx, sy);
      }
      return;
    }
    await _searchArea(size, origin, sx, sy);
    if (_initialPermissionGranted &&
        mounted &&
        controller == _naver &&
        revision == _revision) {
      await _searchMyLocation(size, origin, sx, sy, initial: true);
    }
  }

  bool _locating = false;

  /// Shows the pulsing current-location dot. Returns false when the map was
  /// replaced or the widget unmounted while the icon was being built.
  Future<bool> _showLocation(
    NaverMapController controller,
    NLatLng position,
  ) async {
    const markerSize = Size.square(18);
    final icon = _locationIcon ??= await NOverlayImage.fromWidget(
      context: context,
      size: markerSize,
      widget: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: brandYellow,
          border: Border.all(color: Colors.white, width: 2),
        ),
      ),
    );
    if (!mounted || controller != _naver) return false;
    _locationOverlay = controller.getLocationOverlay()
      ..setPosition(position)
      ..setIcon(icon)
      ..setIconSize(markerSize)
      ..setSubIcon(null)
      ..setCircleOutlineWidth(0)
      ..setIsVisible(true);
    if (!_pulse.isAnimating) _pulse.repeat();
    return true;
  }

  Future<void> _searchMyLocation(
    Size size,
    Offset origin,
    double sx,
    double sy, {
    bool initial = false,
  }) async {
    final controller = _naver;
    if (controller == null || _locating || _searching) return;
    setState(() => _locating = true);
    final revision = _revision;
    var moved = false;
    try {
      final tracker = NDefaultMyLocationTracker();
      final granted = Theme.of(context).platform == TargetPlatform.android
          ? await requestAndroidMapLocation() == MapLocationPermission.granted
          : await tracker.requestLocationPermission() ==
                NDefaultMyLocationTrackerPermissionStatus.granted;
      if (!mounted || revision != _revision) return;
      if (granted) {
        final position = await tracker.getCurrentPositionOnce().timeout(
          const Duration(seconds: 12),
        );
        if (!mounted || revision != _revision) return;
        if (!await _showLocation(controller, position)) return;
        if (revision != _revision) return;
        await controller.updateCamera(
          NCameraUpdate.scrollAndZoomTo(target: position, zoom: 14),
        );
        moved = true;
      } else if (!initial) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('위치 권한이 없어 현재 지도 영역을 조회합니다.')),
        );
      }
    } catch (_) {
      if (!initial && mounted && revision == _revision) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('현재 위치를 확인하지 못해 지도 영역을 조회합니다.')),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
    if ((!initial || moved || _areaData == null) &&
        mounted &&
        revision == _revision &&
        controller == _naver) {
      await _searchArea(size, origin, sx, sy);
    }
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
      final request = Completer<void>();
      setState(() => _areaRequest = request);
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
        final records = <Map<String, dynamic>>[];
        const pageSize = 200;
        String? lastCode;
        while (true) {
          var query = Supabase.instance.client
              .from('kindergartens')
              .select('code,${PublicMapData.recordColumns}')
              .gte('latitude', bounds.southLatitude)
              .lte('latitude', bounds.northLatitude)
              .gte('longitude', bounds.westLongitude)
              .lte('longitude', bounds.eastLongitude);
          if (lastCode != null) query = query.gt('code', lastCode);
          final rows = await query
              .order('code', ascending: true)
              .limit(pageSize);
          if (!mounted || revision != _revision || controller != _naver) return;
          records.addAll(rows.map(PublicMapData.disclosureFromRow));
          if (rows.length < pageSize) break;
          lastCode = rows.last['code'] as String;
        }
        final result = data.withRecords(records);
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
          setState(() => _areaChanged = true);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('기관을 조회하지 못했어요. 다시 시도해 주세요.')),
          );
        }
      } finally {
        request.complete();
        if (mounted) setState(() => _areaRequest = null);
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
    _mapLoadDeadline?.cancel();
    _mapAuthFailed.removeListener(_onMapAuthChanged);
    _finishMapLoad?.call();
    _pulse.dispose();
    _camera.dispose();
    super.dispose();
  }

  NLatLng? _locationOf(Institution institution) {
    final latitude = institution.disclosure['latitude'];
    final longitude = institution.disclosure['longitude'];
    if (latitude is num && longitude is num) {
      return NLatLng(latitude.toDouble(), longitude.toDouble());
    }
    return (_areaData ?? widget.publicMap)?.coordinates[institution.id];
  }

  void _open(Institution institution) {
    setState(() {
      _selectedInstitution = institution.id;
    });
    showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => InstitutionSheet(
        institution: institution,
        store: widget.store,
        catalog: (_areaData ?? widget.publicMap)?.institutions ?? institutions,
      ),
    ).then((showLocation) async {
      if (!mounted) return;
      setState(() => _selectedInstitution = null);
      final target = _locationOf(institution);
      if (showLocation == true && target != null) {
        await _naver?.updateCamera(
          NCameraUpdate.scrollAndZoomTo(target: target),
        );
      }
    });
  }

  /// 위치 권한이 없으면 홈에서 권한 시트만 띄우고 동네이야기는 열지 않는다.
  Future<void> _openStories([SuggestedQuestion? question]) async {
    final services = widget.community;
    if (!await services.hasLocationPermission()) {
      if (!mounted) return;
      final granted = await showLocationPermissionSheet(context);
      if (!granted) return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            NeighborhoodStoriesScreen(services: services, question: question),
      ),
    );
  }

  Future<void> _openSearch(
    List<Institution> candidates,
    String region,
    Future<void> Function() refreshArea,
  ) async {
    final institution = await Navigator.of(context).push<Institution>(
      MaterialPageRoute(
        builder: (context) => InstitutionSearch(
          institutions: candidates,
          region: region,
          databaseMap: widget.useNaverMap ? widget.publicMap : null,
        ),
      ),
    );
    if (!mounted || institution == null) return;
    final target = _locationOf(institution);
    final controller = _naver;
    if (target != null && controller != null) {
      final revision = ++_revision;
      try {
        final canceled = await controller.updateCamera(
          NCameraUpdate.scrollAndZoomTo(target: target, zoom: 14),
        );
        await _areaRequest?.future;
        if (!mounted) return;
        if (!canceled && revision == _revision && controller == _naver) {
          await refreshArea();
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('지도 위치를 이동하지 못했어요.')));
        }
      }
    }
    if (mounted) _open(institution);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final publicMap = widget.publicMap;
    final isPublic = publicMap != null;
    final region = isPublic ? '현재 지도 영역' : '안양시 만안구 안양6동 안양천서로 177';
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
            final insets = MediaQuery.paddingOf(context);
            final leftMargin = math.max(14.0, insets.left);
            final rightMargin = math.max(14.0, insets.right);
            final buttonMargin = math.max(leftMargin, rightMargin);
            final origin = isPublic
                ? Offset(11, bounds.maxHeight * .07)
                : Offset.zero;
            final sx = (bounds.maxWidth - origin.dx * 2) / mapWidth;
            final sy = (bounds.maxHeight - origin.dy) / mapHeight;
            _locateFromMap = () =>
                _searchMyLocation(bounds.biggest, origin, sx, sy);
            final markerWidth = isPublic ? 44.0 : 124.0;
            return Stack(
              fit: StackFit.expand,
              children: [
                if (publicMap != null && widget.useNaverMap)
                  ValueListenableBuilder<bool>(
                    valueListenable: _mapAuthFailed,
                    builder: (context, failed, _) => failed
                        ? const Center(child: Text('네이버 지도 인증을 확인해 주세요.'))
                        // Wait for the first location so the map opens there;
                        // the loading overlay covers this moment.
                        : !_initialTargetResolved
                        ? const SizedBox.shrink()
                        : NaverMap(
                            options: NaverMapViewOptions(
                              logoAlign: NLogoAlign.leftBottom,
                              scaleBarEnable: false,
                              logoMargin: EdgeInsets.only(
                                left: leftMargin,
                                bottom: MediaQuery.paddingOf(
                                  context,
                                ).bottom.clamp(12.0, double.infinity),
                              ),
                              initialCameraPosition: NCameraPosition(
                                target: _initialTarget ?? PublicMapData.center,
                                zoom: 14,
                              ),
                              contentPadding: const EdgeInsets.only(top: 90),
                            ),
                            onCameraChange: (reason, _) {
                              if (reason == NCameraUpdateReason.gesture ||
                                  reason == NCameraUpdateReason.control) {
                                _onMapMoved();
                              }
                            },
                            onMapLoaded: () {
                              debugPrint('Naver Map loaded');
                              _mapLoadDeadline?.cancel();
                              _mapLoaded = true;
                              _finishMapLoad?.call();
                              _loadInitialArea(bounds.biggest, origin, sx, sy);
                            },
                            onMapReady: (controller) {
                              debugPrint('Naver Map ready');
                              // Tile loading can stall even with a usable controller.
                              if (!_mapLoaded) {
                                _mapLoadDeadline?.cancel();
                                _mapLoadDeadline = Timer(
                                  const Duration(seconds: 12),
                                  () {
                                    if (!mounted ||
                                        _mapAuthFailed.value ||
                                        _naver != controller) {
                                      return;
                                    }
                                    debugPrint(
                                      'Naver Map tile loading timed out',
                                    );
                                    _finishMapLoad?.call();
                                    _loadInitialArea(
                                      bounds.biggest,
                                      origin,
                                      sx,
                                      sy,
                                    );
                                  },
                                );
                              }
                              setState(() => _naver = controller);
                              if (_mapLoaded) {
                                _loadInitialArea(
                                  bounds.biggest,
                                  origin,
                                  sx,
                                  sy,
                                );
                              }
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
                                  (institution.showRecruitmentLabel && isPublic
                                          ? 72
                                          : markerWidth) /
                                      2,
                              top:
                                  origin.dy +
                                  institution.position!.dy * sy -
                                  (isPublic ? 22 : 20) -
                                  (institution.showRecruitmentLabel ? 24 : 0),
                              width:
                                  institution.showRecruitmentLabel && isPublic
                                  ? 72
                                  : markerWidth,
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
                    // 가로 모드는 상단 safe area가 0이라 검색창이 화면 끝에
                    // 붙으므로 공지 화면 내비바와 같은 16pt를 확보한다.
                    minimum: EdgeInsets.fromLTRB(
                      16,
                      MediaQuery.orientationOf(context) == Orientation.landscape
                          ? 16
                          : 0,
                      16,
                      0,
                    ),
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
                                    onTap: () => _openSearch(
                                      visible,
                                      region,
                                      () => _searchArea(
                                        bounds.biggest,
                                        origin,
                                        sx,
                                        sy,
                                      ),
                                    ),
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
                                              '유치원 검색',
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                    color: colors.onSurface,
                                                    fontWeight: FontWeight.w600,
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
                              _ProfileButton(
                                store: widget.store,
                                map: _areaData ?? widget.publicMap,
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          const Row(
                            children: [
                              Expanded(child: AdmissionNotice()),
                              SizedBox(width: 8),
                              InboxButton(openPost: openPushPost),
                            ],
                          ),
                          const SizedBox(height: 5),
                          if (_areaChanged)
                            Center(
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 버튼만 좌우 여백을 맞추고 지도 로고와 축척은 그대로 둔다.
                        Padding(
                          padding: EdgeInsets.only(
                            left: buttonMargin - leftMargin,
                            right: buttonMargin - rightMargin,
                          ),
                          child: Row(
                            children: [
                              FloatingActionButton.small(
                                tooltip: isPublic
                                    ? '현재 위치에서 조회'
                                    : '안양천서로 177 예시 위치로 이동',
                                backgroundColor: colors.surface,
                                foregroundColor: colors.onSurface,
                                shape: const CircleBorder(),
                                onPressed: () {
                                  if (isPublic && widget.useNaverMap) {
                                    _locateFromMap?.call();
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
                              const SizedBox(width: 12),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: StoriesEntryCard(
                                    key: const Key('open-neighborhood-stories'),
                                    onOpen: () => _openStories(),
                                    onAsk: _openStories,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (isPublic && widget.useNaverMap)
                          Padding(
                            padding: EdgeInsets.only(
                              left: _naverLogoSize.width + 8,
                            ),
                            child: SizedBox(
                              height: _naverLogoSize.height,
                              child: Center(
                                widthFactor: 1,
                                child: IgnorePointer(
                                  child: NMapScaleBarWidget(
                                    naverMapController: _naver,
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          Row(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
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
                                            ? '© OpenStreetMap contributors · ODbL'
                                            : '안양6동 · 예시 지도',
                                        textAlign: TextAlign.left,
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
    final label = Image.asset(
      'assets/recruitment-label.png',
      width: 72,
      height: 22,
      semanticLabel: '추가모집중',
    );
    if (!institution.isExample) {
      return Tooltip(
        message: institution.name,
        child: Semantics(
          button: true,
          child: GestureDetector(
            key: ValueKey('marker-${institution.id}'),
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Column(
              children: [
                if (institution.showRecruitmentLabel) ...[
                  label,
                  const SizedBox(height: 2),
                ],
                SizedBox.square(
                  dimension: 44,
                  child: Center(
                    child: InstitutionBadge(
                      institution.type,
                      size: selected ? 40 : 30,
                      pin: true,
                    ),
                  ),
                ),
              ],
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
            if (institution.showRecruitmentLabel) ...[
              label,
              const SizedBox(height: 2),
            ],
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
  const _ProfileButton({required this.store, required this.map});
  final ReviewStore store;
  final PublicMapData? map;

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    final colors = Theme.of(context).colorScheme;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = auth.currentUser;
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
            onPressed: () async {
              final navigator = Navigator.of(context);
              if (auth.currentUser == null) {
                await navigator.push<void>(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              }
              if (!context.mounted || auth.currentUser == null) return;
              await navigator.push<void>(
                MaterialPageRoute(
                  builder: (_) => ProfileScreen(store: store, map: map),
                ),
              );
            },
            icon: ProfileAvatar(user: user, size: 42),
          ),
        );
      },
    );
  }
}
