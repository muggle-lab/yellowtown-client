import 'package:flutter/material.dart';

PreferredSizeWidget profileAppBar(
  BuildContext context,
  String title, {
  TextStyle? titleStyle,
  List<Widget>? actions,
}) {
  final background = Theme.of(context).colorScheme.surfaceContainerLow;
  final bar = AppBar(
    backgroundColor: background,
    elevation: 0,
    scrolledUnderElevation: 0,
    surfaceTintColor: Colors.transparent,
    centerTitle: false,
    actions: actions,
    title: Text(
      title,
      style:
          titleStyle ??
          const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
    ),
  );
  // 가로 모드는 상단 safe area가 0이라 내비바가 화면 끝에 붙는다.
  // 공지·로그인 화면과 같이 16pt 여백을 두고 내비바를 내려 그린다.
  final media = MediaQuery.of(context);
  if (media.orientation != Orientation.landscape || media.padding.top != 0) {
    return bar;
  }
  const gap = 16.0;
  return PreferredSize(
    preferredSize: Size.fromHeight(bar.preferredSize.height + gap),
    child: ColoredBox(
      color: background,
      child: Padding(
        padding: const EdgeInsets.only(top: gap),
        child: bar,
      ),
    ),
  );
}
