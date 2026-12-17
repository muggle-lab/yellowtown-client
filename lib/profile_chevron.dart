import 'package:flutter/material.dart';

Icon profileChevron(BuildContext context, {String? semanticLabel}) {
  final colors = Theme.of(context).colorScheme;
  return Icon(
    Icons.chevron_right,
    size: 22,
    color: colors.brightness == Brightness.dark
        ? colors.onSurfaceVariant
        : const Color(0xff97a1ad),
    semanticLabel: semanticLabel,
  );
}
