import 'package:flutter/material.dart';

AppBar profileAppBar(
  BuildContext context,
  String title, {
  TextStyle? titleStyle,
  List<Widget>? actions,
}) {
  return AppBar(
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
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
}
