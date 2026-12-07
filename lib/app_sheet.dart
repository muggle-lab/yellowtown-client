import 'package:flutter/material.dart';

Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: isScrollControlled,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) {
    final theme = Theme.of(context);
    final text = theme.textTheme.apply(bodyColor: Colors.black);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(onSurfaceVariant: Colors.black),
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
    );
  },
);
