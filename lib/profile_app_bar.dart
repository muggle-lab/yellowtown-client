import 'package:flutter/material.dart';

AppBar profileAppBar(
  BuildContext context,
  String title, {
  TextStyle? titleStyle,
}) {
  return AppBar(
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
    elevation: 0,
    scrolledUnderElevation: 0,
    surfaceTintColor: Colors.transparent,
    centerTitle: false,
    title: Text(
      title,
      style:
          titleStyle ??
          const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
    ),
  );
}
