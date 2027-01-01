import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

enum HomeTab {
  /// 첫 화면인 지도.
  map('홈', 'assets/tab/home.png'),
  stories('동네 이야기', 'assets/tab/stories.png'),
  profile('내 정보', 'assets/tab/profile.png');

  const HomeTab(this.label, this.icon);
  final String label;

  /// 24pt 아이콘. iOS 네이티브 탭 바도 같은 파일을 읽는다.
  final String icon;
}

const _searchIcon = 'assets/tab/search.png';
const homeTabBarHeight = 62.0;
const _gap = 8.0;

/// 탭 바와 그 위 화면 요소 사이의 거리.
const homeTabBarGap = 8.0;

/// 네이티브 유리의 그림자까지 담도록 뷰를 사방으로 넓히는 길이.
/// ios/Runner/GlassViews.swift의 glassBleed와 같아야 한다.
const _glassBleed = 24.0;

/// 화면 아래 끝에서 탭 바까지의 거리.
double homeTabBarOffset(BuildContext context) {
  final inset = MediaQuery.paddingOf(context).bottom;
  if (inset == 0) return 12;
  // iOS 탭 바는 홈 인디케이터와 겹치는 높이에 뜨고, Android는 내비게이션 바를 피한다.
  return defaultTargetPlatform == TargetPlatform.iOS ? 21 : inset + 8;
}

/// 시스템 리퀴드 글래스를 쓸 수 있는 iOS 26 이상인지 여부.
final bool supportsLiquidGlass =
    Platform.isIOS &&
    (int.tryParse(
              RegExp(
                    r'\d+',
                  ).firstMatch(Platform.operatingSystemVersion)?.group(0) ??
                  '',
            ) ??
            0) >=
        26;

/// 화면 위에 떠 있는 하단 탭과 검색 버튼.
class HomeTabBar extends StatelessWidget {
  const HomeTabBar({
    super.key,
    required this.tab,
    required this.onSelect,
    required this.onSearch,
    this.profileImage,
  });

  final HomeTab tab;

  /// 내 정보 탭 아이콘 자리에 둘 프로필 사진. 없으면 기본 아이콘을 쓴다.
  final ImageProvider? profileImage;

  /// 로그인·위치 권한이 없으면 탭을 바꾸지 않고 끝날 수 있다.
  final Future<void> Function(HomeTab tab) onSelect;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(21, 0, 21, homeTabBarOffset(context)),
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        // 시스템 탭 바는 세 탭일 때 275pt보다 넓어지지 않아, 검색 버튼까지 더한
        // 너비로 묶어야 좌우 여백이 같다.
        constraints: BoxConstraints(maxWidth: supportsLiquidGlass ? 345 : 420),
        child: SizedBox(
          height: homeTabBarHeight,
          child: supportsLiquidGlass
              ? _NativeTabBar(
                  tab: tab,
                  onSelect: onSelect,
                  onSearch: onSearch,
                  profileImage: profileImage,
                )
              : _BlurTabBar(
                  tab: tab,
                  onSelect: onSelect,
                  onSearch: onSearch,
                  profileImage: profileImage,
                ),
        ),
      ),
    ),
  );
}

class _NativeTabBar extends StatefulWidget {
  const _NativeTabBar({
    required this.tab,
    required this.onSelect,
    required this.onSearch,
    required this.profileImage,
  });
  final ImageProvider? profileImage;
  final HomeTab tab;
  final Future<void> Function(HomeTab tab) onSelect;
  final VoidCallback onSearch;

  @override
  State<_NativeTabBar> createState() => _NativeTabBarState();
}

class _NativeTabBarState extends State<_NativeTabBar> {
  MethodChannel? _channel;

  void _created(int id) {
    _channel = MethodChannel('yellowtown/glass_tab_bar_$id')
      ..setMethodCallHandler((call) async {
        if (!mounted) return;
        switch (call.method) {
          case 'tab':
            await widget.onSelect(HomeTab.values[call.arguments as int]);
            // 네이티브 바는 누르는 즉시 선택되므로, 이동이 취소되면 되돌린다.
            if (mounted) await _sync();
          case 'search':
            widget.onSearch();
        }
      });
    _sync();
    if (widget.profileImage != null) _syncProfile();
  }

  Future<void> _syncProfile() async {
    final image = widget.profileImage;
    final icon = image == null ? null : await _circleIcon(image);
    // 불러오는 사이 사진이 바뀌었으면 나중 것만 반영한다.
    if (!mounted || image != widget.profileImage) return;
    await _channel?.invokeMethod<void>('profileIcon', icon);
  }

  Future<void> _sync() async =>
      _channel?.invokeMethod<void>('select', widget.tab.index);

  @override
  void didUpdateWidget(_NativeTabBar old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) _sync();
    if (old.profileImage != widget.profileImage) _syncProfile();
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _GlassBleed(
    child: UiKitView(
      viewType: 'yellowtown/glass_tab_bar',
      creationParams: {
        'labels': [for (final tab in HomeTab.values) tab.label],
        'icons': [for (final tab in HomeTab.values) tab.icon],
        'searchIcon': _searchIcon,
        'index': widget.tab.index,
      },
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: _created,
      // 손가락을 끌어 탭을 옮기는 시스템 동작까지 네이티브 바가 받는다.
      gestureRecognizers: const {
        Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
      },
    ),
  );
}

/// 네이티브 탭 바에 넘길 원형 사진(24pt의 3배). 불러오지 못하면 null이다.
Future<Uint8List?> _circleIcon(ImageProvider provider) async {
  final loaded = Completer<ImageInfo?>();
  final stream = provider.resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener(
    (info, _) => loaded.isCompleted ? info.dispose() : loaded.complete(info),
    onError: (_, _) {
      if (!loaded.isCompleted) loaded.complete(null);
    },
  );
  stream.addListener(listener);
  final info = await loaded.future;
  stream.removeListener(listener);
  if (info == null) return null;
  const size = 72;
  final rect = Offset.zero & const Size.square(72);
  final recorder = ui.PictureRecorder();
  paintImage(
    canvas: Canvas(recorder)..clipPath(Path()..addOval(rect)),
    rect: rect,
    image: info.image,
    fit: BoxFit.cover,
    filterQuality: FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  info.dispose();
  return data?.buffer.asUint8List();
}

/// [child]를 [_glassBleed]만큼 넘치게 그린다. 터치는 원래 크기 안에서만 받는다.
class _GlassBleed extends StatelessWidget {
  const _GlassBleed({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final width = box.maxWidth + _glassBleed * 2;
      final height = box.maxHeight + _glassBleed * 2;
      return OverflowBox(
        minWidth: width,
        maxWidth: width,
        minHeight: height,
        maxHeight: height,
        child: child,
      );
    },
  );
}

class _BlurTabBar extends StatelessWidget {
  const _BlurTabBar({
    required this.tab,
    required this.onSelect,
    required this.onSearch,
    required this.profileImage,
  });
  final ImageProvider? profileImage;
  final HomeTab tab;
  final Future<void> Function(HomeTab tab) onSelect;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: GlassSurface(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  for (final item in HomeTab.values)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: item == tab,
                        child: InkWell(
                          key: Key('tab-${item.name}'),
                          customBorder: const StadiumBorder(),
                          onTap: () => onSelect(item),
                          child: Ink(
                            decoration: ShapeDecoration(
                              shape: const StadiumBorder(),
                              color: item == tab
                                  ? colors.onSurface.withValues(alpha: .09)
                                  : null,
                            ),
                            child: _TabLabel(
                              item.icon,
                              item.label,
                              selected: item == tab,
                              photo: item == HomeTab.profile
                                  ? profileImage
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: _gap),
        SizedBox.square(
          dimension: homeTabBarHeight,
          child: GlassSurface(
            child: Tooltip(
              message: '유치원 검색',
              child: InkWell(
                key: const Key('open-institution-search'),
                customBorder: const CircleBorder(),
                onTap: onSearch,
                child: const _TabLabel(_searchIcon, '검색'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 색까지 칠해 둔 아이콘. ImageIcon처럼 그릴 때 색을 입히면 Android에서 이미지
/// 양옆에 실선이 비친다.
class InkGlyph extends StatelessWidget {
  const InkGlyph(this.asset, {super.key, this.size = 24});
  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Image.asset(asset, width: size, height: size, excludeFromSemantics: true);
}

class _TabLabel extends StatelessWidget {
  const _TabLabel(this.icon, this.label, {this.selected = false, this.photo});
  final String icon;
  final String label;
  final bool selected;

  /// 아이콘 대신 보여줄 사진. 불러오기 전이나 실패하면 아이콘이 남는다.
  final ImageProvider? photo;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    final glyph = InkGlyph(icon);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(height: 2),
        if (photo case final photo?)
          Image(
            image: photo,
            width: 24,
            height: 24,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            frameBuilder: (_, child, frame, _) =>
                frame == null ? glyph : ClipOval(child: child),
            errorBuilder: (_, _, _) => glyph,
          )
        else
          glyph,
        const SizedBox(height: 2.5),
        // 바 높이가 고정이라 큰 글자 설정에서도 한 줄 안에 맞춘다.
        MediaQuery.withNoTextScaling(
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              height: 14 / 11,
              color: color,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// 캡슐 모양 유리 배경. iOS 26 이상은 시스템 글래스, 그 외에는 블러로 그린다.
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final content = Material(type: MaterialType.transparency, child: child);
    if (supportsLiquidGlass) {
      return Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: _GlassBleed(
                child: UiKitView(
                  viewType: 'yellowtown/glass_surface',
                  hitTestBehavior: PlatformViewHitTestBehavior.transparent,
                ),
              ),
            ),
          ),
          content,
        ],
      );
    }
    final surface = Theme.of(context).colorScheme.surface;
    return DecoratedBox(
      decoration: const ShapeDecoration(
        shape: StadiumBorder(),
        shadows: [
          BoxShadow(
            color: Color(0x2e232e3d),
            blurRadius: 22,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: surface.withValues(alpha: .82),
              shape: StadiumBorder(
                side: BorderSide(color: surface.withValues(alpha: .9)),
              ),
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

class GlassCircleButton extends StatelessWidget {
  const GlassCircleButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final String icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: homeTabBarHeight,
    child: GlassSurface(
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        color: Theme.of(context).colorScheme.onSurface,
        icon: InkGlyph(icon),
      ),
    ),
  );
}
