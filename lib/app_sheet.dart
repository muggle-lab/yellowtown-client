import 'dart:math' as math;
import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 시트와 화면 가장자리 사이 간격.
const appSheetMargin = 8.0;

Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: isScrollControlled,
  // 배경과 손잡이는 _FloatingSheet가 여백 안쪽에 직접 그린다.
  backgroundColor: Colors.transparent,
  elevation: 0,
  showDragHandle: false,
  useSafeArea: true,
  builder: (context) {
    final theme = Theme.of(context);
    final text = theme.textTheme.apply(bodyColor: Colors.black);
    return _FloatingSheet(
      child: Theme(
        data: theme.copyWith(
          colorScheme: theme.colorScheme.copyWith(
            onSurfaceVariant: Colors.black,
          ),
          textTheme: text.copyWith(
            titleLarge: text.titleLarge?.copyWith(
              color: theme.colorScheme.onSurface,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.black),
          child: Builder(builder: builder),
        ),
      ),
    );
  },
);

/// iOS 27처럼 좌우와 아래를 띄우고 네 모서리를 둥글린 시트.
class _FloatingSheet extends StatelessWidget {
  const _FloatingSheet({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    // iOS는 홈 인디케이터가 시트 위에 겹치고, Android는 내비게이션 바 위에 띄운다.
    final bottom =
        appSheetMargin +
        (keyboard > 0
            ? keyboard
            : ios
            ? 0
            : media.padding.bottom);
    // 아래 모서리는 기기 화면 모서리와 중심이 같도록 여백만큼 작게 둥글린다.
    final rounded = ios && media.viewPadding.bottom > 0;
    final topRadius = rounded ? 38.0 : 28.0;
    final bottomRadius = rounded
        ? _screenRadius(View.of(context)) - appSheetMargin
        : 28.0;
    double inside(double inset) =>
        ios ? math.max(0, inset - appSheetMargin) : 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(appSheetMargin, 0, appSheetMargin, bottom),
      child: Material(
        color: theme.bottomSheetTheme.modalBackgroundColor,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(topRadius),
            bottom: Radius.circular(bottomRadius),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        // 여백으로 이미 반영한 만큼은 시트 안쪽에서 다시 비우지 않는다.
        child: MediaQuery(
          data: media.copyWith(
            padding: media.padding.copyWith(
              bottom: inside(media.padding.bottom),
            ),
            viewPadding: media.viewPadding.copyWith(
              bottom: inside(media.viewPadding.bottom),
            ),
            viewInsets: media.viewInsets.copyWith(bottom: 0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _DragHandle(),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// iPhone 화면 모서리 곡률. 공개 API가 없어 상단 안전 영역 크기로 세대를 가늠한다.
double _screenRadius(FlutterView view) {
  final padding = view.viewPadding;
  // 가로 모드에서는 상단 안전 영역이 좌우로 옮겨 간다.
  final inset =
      math.max(padding.top, math.max(padding.left, padding.right)) /
      view.devicePixelRatio;
  if (inset >= 61) return 62;
  if (inset >= 55) return 55;
  return 46;
}

class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) => Semantics(
    label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    container: true,
    button: true,
    onTap: () => Navigator.maybePop(context),
    child: SizedBox(
      height: 48,
      child: Center(
        child: Container(
          width: 32,
          height: 4,
          decoration: BoxDecoration(
            color: Theme.of(context).bottomSheetTheme.dragHandleColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    ),
  );
}
