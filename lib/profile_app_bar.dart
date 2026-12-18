import 'package:flutter/material.dart';

PreferredSizeWidget profileAppBar(
  BuildContext context,
  String title, {
  Color? backgroundColor,
  Color? foregroundColor,
  TextStyle? titleStyle,
  List<Widget>? actions,
}) {
  final background =
      backgroundColor ?? Theme.of(context).colorScheme.surfaceContainerLow;
  final bar = AppBar(
    backgroundColor: background,
    foregroundColor: foregroundColor,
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

class ProfileSettingsButton extends StatelessWidget {
  const ProfileSettingsButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });
  final String tooltip;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 11),
      child: IconButton(
        tooltip: tooltip,
        padding: const EdgeInsets.all(5),
        icon: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colors.surface,
            boxShadow: const [
              BoxShadow(
                color: Color(0x1414273c),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Icon(
            Icons.settings_outlined,
            size: 22,
            color: colors.onSurface,
          ),
        ),
        onPressed: onPressed,
      ),
    );
  }
}
